package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"net/http"
	"os/exec"
	"strconv"
	"strings"

	"google.golang.org/genai"
)

const (
	transcriptionWindowSeconds = 180.0 // stereo 16k PCM <= 11.6MB; base64 fits inline request limit
	minRecoveryWindowSeconds   = 30.0
	maxRecoveryAudioBytes      = 128 << 20
	maxTranscriptionCalls      = 64
)

var (
	errTruncatedTranscription = errors.New("transcription output limit reached")
	errInvalidTranscription   = errors.New("invalid or incomplete transcription")
	errGenerationIncomplete   = errors.New("generation did not finish normally")
	errRecoveryBudget         = errors.New("transcription recovery budget exceeded")
)

// JSON validity is not a completeness signal. Even valid JSON with MAX_TOKENS is rejected.
func requireCompleteGeneration(resp *genai.GenerateContentResponse) error {
	if resp == nil || len(resp.Candidates) != 1 || resp.Candidates[0] == nil {
		return errGenerationIncomplete
	}
	switch resp.Candidates[0].FinishReason {
	case genai.FinishReasonStop:
		return nil
	case genai.FinishReasonMaxTokens:
		return errTruncatedTranscription
	default:
		return errGenerationIncomplete
	}
}

// Commands never expose stderr (decoders can echo media metadata or paths).
func probeAudioDuration(ctx context.Context, path string) (float64, error) {
	out, err := exec.CommandContext(ctx, "ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path).Output()
	if err != nil {
		return 0, errors.New("audio duration unavailable")
	}
	d, err := strconv.ParseFloat(strings.TrimSpace(string(out)), 64)
	if err != nil || math.IsNaN(d) || math.IsInf(d, 0) || d <= 0 {
		return 0, errors.New("invalid audio duration")
	}
	return d, nil
}

func extractAudioWindow(ctx context.Context, path string, start, length float64) ([]byte, error) {
	// Decode from the beginning before trimming for sample-accurate continuous windows,
	// including compressed/VBR inputs. No stream-copy or approximate keyframe cuts.
	cmd := exec.CommandContext(ctx, "ffmpeg", "-nostdin", "-v", "error", "-i", path, "-ss", fmt.Sprintf("%.6f", start), "-t", fmt.Sprintf("%.6f", length), "-vn", "-map", "0:a:0", "-ar", "16000", "-ac", "2", "-c:a", "pcm_s16le", "-f", "wav", "pipe:1")
	var out bytes.Buffer
	cmd.Stdout = &out
	if err := cmd.Run(); err != nil {
		return nil, errors.New("audio window extraction failed")
	}
	if out.Len() < 44 || out.Len() > 12<<20 {
		return nil, errors.New("invalid audio window size")
	}
	audio := out.Bytes()
	// ffmpeg cannot seek stdout, so its streaming RIFF/data lengths are unknown.
	// Finalize both lengths before giving the WAV to an upstream decoder.
	if err := finalizeWAV(audio); err != nil {
		return nil, err
	}
	return audio, nil
}

func segmentSeconds(value string) (int, error) {
	parts := strings.Split(value, ":")
	if len(parts) < 2 || len(parts) > 3 {
		return 0, errInvalidTranscription
	}
	total := 0
	for i, p := range parts {
		if p == "" {
			return 0, errInvalidTranscription
		}
		for _, c := range p {
			if c < '0' || c > '9' {
				return 0, errInvalidTranscription
			}
		}
		n, err := strconv.Atoi(p)
		if err != nil || n > 1_000_000 || (i > 0 && n >= 60) {
			return 0, errInvalidTranscription
		}
		total = total*60 + n
	}
	return total, nil
}
func timestamp(seconds int) string { return fmt.Sprintf("%d:%02d", seconds/60, seconds%60) }

// All-or-nothing: do not publish any prefix if any later window fails.
// A truncated window is replaced by both children, never appended to its prefix.
func transcribeAudioWindows(ctx context.Context, duration float64, language string, fetch func(float64, float64) (*transcriptionResult, error)) (*transcriptionResult, error) {
	if duration <= 0 || math.IsNaN(duration) || math.IsInf(duration, 0) || duration > transcriptionWindowSeconds*maxTranscriptionCalls {
		return nil, errRecoveryBudget
	}
	calls := 0
	var visit func(float64, float64) ([]transcriptionSegment, []string, error)
	visit = func(start, length float64) ([]transcriptionSegment, []string, error) {
		if err := ctx.Err(); err != nil {
			return nil, nil, err
		}
		calls++
		if calls > maxTranscriptionCalls {
			return nil, nil, errRecoveryBudget
		}
		r, err := fetch(start, length)
		if err == nil {
			if r == nil {
				err = errInvalidTranscription
			} else {
				last := -1
				for _, seg := range r.Segments {
					second, e := segmentSeconds(seg.Time)
					if e != nil || second < last || float64(second) >= length || strings.TrimSpace(seg.Text) == "" {
						err = errInvalidTranscription
						break
					}
					last = second
				}
			}
		}
		if errors.Is(err, errTruncatedTranscription) || errors.Is(err, errInvalidTranscription) {
			if length/2 < minRecoveryWindowSeconds {
				return nil, nil, err
			}
			left, ls, e := visit(start, length/2)
			if e != nil {
				return nil, nil, e
			}
			right, rs, e := visit(start+length/2, length/2)
			if e != nil {
				return nil, nil, e
			}
			return append(left, right...), append(ls, rs...), nil
		}
		if err != nil {
			return nil, nil, err
		}
		// Speaker letters in independent chunks cannot reliably identify the same person.
		segs := append([]transcriptionSegment(nil), r.Segments...)
		for i := range segs {
			second, _ := segmentSeconds(segs[i].Time)
			segs[i].Time = timestamp(int(math.Floor(start)) + second)
			if length != duration && segs[i].Speaker != "" {
				segs[i].Speaker = timestamp(int(start)) + "/" + segs[i].Speaker
			}
		}
		summaries := []string{}
		if strings.TrimSpace(r.Summary) != "" {
			summaries = append(summaries, r.Summary)
		}
		return segs, summaries, nil
	}
	var segments []transcriptionSegment
	var summaries []string
	for start := 0.0; start < duration; start += transcriptionWindowSeconds {
		length := math.Min(transcriptionWindowSeconds, duration-start)
		s, summary, err := visit(start, length)
		if err != nil {
			return nil, err
		}
		segments = append(segments, s...)
		summaries = append(summaries, summary...)
	}
	return newTranscriptionResult(segments, strings.Join(summaries, "\n"), language), nil
}

// Cleanup is gated by a fully generated result AND successful response encoding.
func writeTranscriptionResult(w http.ResponseWriter, result *transcriptionResult, cleanup func()) error {
	if result == nil {
		return errInvalidTranscription
	}
	w.Header().Set("Content-Type", "application/json")
	if err := json.NewEncoder(w).Encode(result); err != nil {
		return err
	}
	cleanup()
	return nil
}

func finalizeWAV(audio []byte) error {
	if len(audio) < 44 || string(audio[:4]) != "RIFF" || string(audio[8:12]) != "WAVE" {
		return errors.New("invalid generated WAV")
	}
	for offset := 12; offset+8 <= len(audio); {
		if string(audio[offset:offset+4]) == "data" {
			binary.LittleEndian.PutUint32(audio[4:8], uint32(len(audio)-8))
			binary.LittleEndian.PutUint32(audio[offset+4:offset+8], uint32(len(audio)-offset-8))
			return nil
		}
		size := int(binary.LittleEndian.Uint32(audio[offset+4 : offset+8]))
		if size > len(audio)-offset-8 {
			return errors.New("invalid generated WAV chunk")
		}
		offset += 8 + size + (size % 2)
	}
	return errors.New("generated WAV has no data")
}
