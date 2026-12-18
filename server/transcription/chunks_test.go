package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/genai"
)

func completed(reason genai.FinishReason) *genai.GenerateContentResponse {
	return &genai.GenerateContentResponse{Candidates: []*genai.Candidate{{FinishReason: reason, Content: &genai.Content{Parts: []*genai.Part{{Text: `{"segments":[{"time":"0:00","text":"valid prefix"}],"summary":""}`}}}}}}
}
func TestGenerationCompleteness(t *testing.T) {
	for _, reason := range []genai.FinishReason{genai.FinishReasonMaxTokens, genai.FinishReasonSafety, genai.FinishReasonUnspecified} {
		if requireCompleteGeneration(completed(reason)) == nil {
			t.Fatalf("accepted %v", reason)
		}
	}
	if requireCompleteGeneration(nil) == nil || requireCompleteGeneration(&genai.GenerateContentResponse{}) == nil {
		t.Fatal("missing candidate accepted")
	}
	if err := requireCompleteGeneration(completed(genai.FinishReasonStop)); err != nil {
		t.Fatal(err)
	}
	// No usage metadata: completion must still be checked.
	calls := 0
	r, err := transcribeWithRetry("en", func() (string, error) {
		calls++
		resp := completed(genai.FinishReasonMaxTokens)
		if err := requireCompleteGeneration(resp); err != nil {
			return "", err
		}
		return resp.Text(), nil
	})
	if r != nil || !errors.Is(err, errTruncatedTranscription) || calls != 1 {
		t.Fatalf("accepted prefix or retried same input: %v %d", err, calls)
	}
}
func example(text string) *transcriptionResult {
	return newTranscriptionResult([]transcriptionSegment{{Time: "0:00", Speaker: "A", Text: text}}, "summary", "en")
}
func TestWindowRecoveryReplacesPrefixAndOffsets(t *testing.T) {
	var windows [][2]float64
	r, err := transcribeAudioWindows(context.Background(), 360, "en", func(start, length float64) (*transcriptionResult, error) {
		windows = append(windows, [2]float64{start, length})
		if start == 0 && length == 180 {
			return example("MUST NOT KEEP"), errTruncatedTranscription
		}
		return example("complete"), nil
	})
	if err != nil {
		t.Fatal(err)
	}
	want := [][2]float64{{0, 180}, {0, 90}, {90, 90}, {180, 180}}
	if len(windows) != len(want) {
		t.Fatalf("windows=%v", windows)
	}
	for i := range want {
		if windows[i] != want[i] {
			t.Fatalf("windows=%v", windows)
		}
	}
	if r.Transcription != "complete complete complete" || len(r.Segments) != 3 {
		t.Fatalf("prefix retained: %+v", r)
	}
	for i, time := range []string{"0:00", "1:30", "3:00"} {
		if r.Segments[i].Time != time {
			t.Fatalf("offset=%s", r.Segments[i].Time)
		}
	}
	if r.Segments[0].Speaker == r.Segments[1].Speaker {
		t.Fatal("independent chunk speakers merged")
	}
}
func TestWindowFailureIsAtomic(t *testing.T) {
	for _, failure := range []error{errTruncatedTranscription, errInvalidTranscription, context.DeadlineExceeded, errGenerationIncomplete} {
		calls := 0
		r, err := transcribeAudioWindows(context.Background(), 360, "ja", func(start, length float64) (*transcriptionResult, error) {
			calls++
			if start == 0 {
				return example("prefix"), nil
			}
			return nil, failure
		})
		if r != nil || err == nil {
			t.Fatal("later failure returned partial success")
		}
		if calls > 16 {
			t.Fatalf("unbounded recovery: %d", calls)
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, err := transcribeAudioWindows(ctx, 100, "ja", func(float64, float64) (*transcriptionResult, error) { t.Fatal("called after cancel"); return nil, nil })
	if !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
}
func TestWindowTimestampValidation(t *testing.T) {
	for _, value := range []string{"-1:00", "0:99", "oops", "5:00"} {
		r, err := transcribeAudioWindows(context.Background(), 30, "en", func(float64, float64) (*transcriptionResult, error) {
			v := example("x")
			v.Segments[0].Time = value
			return v, nil
		})
		if r != nil || err == nil {
			t.Fatalf("accepted invalid time %s", value)
		}
	}
	r, err := transcribeAudioWindows(context.Background(), 180.5, "en", func(float64, float64) (*transcriptionResult, error) { return example("x"), nil })
	if err != nil || len(r.Segments) != 2 || r.Segments[1].Time != "3:00" {
		t.Fatalf("lost fractional tail: %v %+v", err, r)
	}
}
func TestTranscriptionLoggingDoesNotContainText(t *testing.T) {
	var logs bytes.Buffer
	old := log.Writer()
	log.SetOutput(&logs)
	defer log.SetOutput(old)
	_, _ = transcribeWithRetry("ja", func() (string, error) { return `{"segments":[{"time":"0:00","text":"PRIVATE"}],"summary":123456}`, nil })
	if strings.Contains(logs.String(), "PRIVATE") || strings.Contains(logs.String(), "123456") {
		t.Fatalf("body in log")
	}
}

type failedResponse struct{ header http.Header }

func (w failedResponse) Header() http.Header       { return w.header }
func (w failedResponse) WriteHeader(int)           {}
func (w failedResponse) Write([]byte) (int, error) { return 0, io.ErrClosedPipe }
func TestResponseCleanupOnlyAfterCompleteWrite(t *testing.T) {
	deleted := false
	if err := writeTranscriptionResult(failedResponse{http.Header{}}, example("ok"), func() { deleted = true }); err == nil || deleted {
		t.Fatal("deleted input after failed write")
	}
	w := httptest.NewRecorder()
	if err := writeTranscriptionResult(w, example("ok"), func() { deleted = true }); err != nil || !deleted {
		t.Fatalf("completion failed %v", err)
	}
	var got transcriptionResult
	if err := json.Unmarshal(w.Body.Bytes(), &got); err != nil || got.Transcription != "ok" {
		t.Fatal("bad response")
	}
}

// Actual WAV -> ffprobe -> ffmpeg; no user audio or paid model requests.
func TestPhysicalWindowCoverage(t *testing.T) {
	if _, err := exec.LookPath("ffmpeg"); err != nil {
		t.Fatal("ffmpeg is a deployment requirement")
	}
	path := filepath.Join(t.TempDir(), "synthetic.wav")
	const rate = 16000
	const samples = rate * 4
	var wav bytes.Buffer
	wav.WriteString("RIFF")
	binary.Write(&wav, binary.LittleEndian, uint32(36+samples*4))
	wav.WriteString("WAVEfmt ")
	binary.Write(&wav, binary.LittleEndian, uint32(16))
	binary.Write(&wav, binary.LittleEndian, uint16(1))
	binary.Write(&wav, binary.LittleEndian, uint16(2))
	binary.Write(&wav, binary.LittleEndian, uint32(rate))
	binary.Write(&wav, binary.LittleEndian, uint32(rate*4))
	binary.Write(&wav, binary.LittleEndian, uint16(4))
	binary.Write(&wav, binary.LittleEndian, uint16(16))
	wav.WriteString("data")
	binary.Write(&wav, binary.LittleEndian, uint32(samples*4))
	for i := 0; i < samples; i++ {
		v := int16(i % 1000)
		binary.Write(&wav, binary.LittleEndian, v)
		binary.Write(&wav, binary.LittleEndian, -v)
	}
	if err := os.WriteFile(path, wav.Bytes(), 0600); err != nil {
		t.Fatal(err)
	}
	d, err := probeAudioDuration(context.Background(), path)
	if err != nil || d != 4 {
		t.Fatalf("duration %v %v", d, err)
	}
	for i := 0; i < 2; i++ {
		audio, err := extractAudioWindow(context.Background(), path, float64(i*2), 2)
		if err != nil {
			t.Fatal(err)
		}
		if int(binary.LittleEndian.Uint32(audio[4:8])) != len(audio)-8 {
			t.Fatal("streaming RIFF length not finalized")
		}
		chunk := filepath.Join(t.TempDir(), "chunk.wav")
		os.WriteFile(chunk, audio, 0600)
		// Compare decoded PCM bytes, including the split boundary and both stereo channels.
		pcm, err := exec.Command("ffmpeg", "-v", "error", "-i", chunk, "-f", "s16le", "pipe:1").Output()
		if err != nil {
			t.Fatal(err)
		}
		expected := wav.Bytes()[44+i*rate*8 : 44+(i+1)*rate*8]
		if !bytes.Equal(pcm, expected) {
			t.Fatalf("physical split lost/duplicated samples at chunk %d", i)
		}
	}
}

func TestWindowRecoveryBudget(t *testing.T) {
	calls := 0
	r, err := transcribeAudioWindows(context.Background(), transcriptionWindowSeconds*maxTranscriptionCalls, "ja", func(start, length float64) (*transcriptionResult, error) {
		calls++
		if length == 180 {
			return nil, errTruncatedTranscription
		}
		return example("x"), nil
	})
	if r != nil || !errors.Is(err, errRecoveryBudget) || calls > maxTranscriptionCalls {
		t.Fatalf("unbounded budget calls=%d err=%v", calls, err)
	}
}
func TestSilentOrMalformedGenerationIsNotSalvaged(t *testing.T) {
	for _, raw := range []string{`{"segments":[{"time":"0:00","text":"x"}]}`, `{"segments":null,"summary":""}`, `{"segments":[],"summary":""}`} {
		r, err := transcribeWithRetry("ja", func() (string, error) { return raw, nil })
		if r != nil || !errors.Is(err, errInvalidTranscription) {
			t.Fatalf("accepted incomplete structure")
		}
	}
}
