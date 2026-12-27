package main

import (
	"google.golang.org/genai"
	"net/http/httptest"
	"testing"
)

func TestUsageGroups(t *testing.T) {
	for _, label := range []string{"ios-paid", "ios-free", "ios-trial", "ios-unknown", "", "ios-trial extra", "untrusted"} {
		r := httptest.NewRequest("POST", "/minutes", nil)
		r.Header.Set("X-AI-Usage", label)
		want := "unknown"
		if label == "ios-paid" || label == "ios-free" || label == "ios-trial" || label == "ios-unknown" {
			want = label
		}
		if got := usageGroup(r); got != want {
			t.Errorf("group %q, want %q", got, want)
		}
	}
}
func TestPromptBreakdown(t *testing.T) {
	a, b := promptBreakdown([]*genai.ModalityTokenCount{nil, {Modality: genai.MediaModalityAudio, TokenCount: 3}, {Modality: genai.MediaModalityAudio, TokenCount: 8}, {Modality: genai.MediaModalityText, TokenCount: 7}})
	if a != 11 || b != 7 {
		t.Fatal(a, b)
	}
	if a, b := promptBreakdown(nil); a != 0 || b != 0 {
		t.Fatal(a, b)
	}
}
