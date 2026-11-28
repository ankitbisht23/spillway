package loadgen

import (
	"context"
	"net/http"
	"testing"
	"time"

	"pgregory.net/rapid"
)

// TestStopLongSchedule cancels cmd/demo-traffic's base-load shape, a
// 100-year schedule at 140 rps, after 100 ms: Run returns at once and
// counts the rest as dropped instead of walking ~4.4e11 due times. The 5 s
// bound leaves room for the laptop's host stalls (up to ~820 ms,
// ADR-0026/0034); before the fix Run did not return at all.
func TestStopLongSchedule(t *testing.T) {
	const years100 = 100 * 365 * 24 * time.Hour
	g := Generator{Clock: RealClock{}, Rate: 140, Duration: years100, MaxInFlight: 100,
		Do: func(context.Context, time.Time) (int, string, error) { return http.StatusOK, "HTTP/1.1", nil }}
	ctx, cancel := context.WithTimeout(t.Context(), 100*time.Millisecond)
	defer cancel()
	done := make(chan Result, 1)
	go func() { done <- g.Run(ctx) }()
	select {
	case r := <-done:
		want := int64(years100/time.Second) * 140
		if r.Requests.Scheduled != want || r.Requests.Sent == 0 || r.Requests.Sent > 1000 {
			t.Errorf("requests = %+v, want %d scheduled and a few sent", r.Requests, want)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("Run still running 5 s after the cancel")
	}
}

// TestUnsent checks the counted rest of a stopped schedule against walking
// it, as the generator did before, with and without toggled slots, and the
// due-time formula against i·per/rate.
func TestUnsent(t *testing.T) {
	rapid.Check(t, func(t *rapid.T) {
		start := time.Unix(1_000_000, 0)
		g := Generator{
			Rate:     rapid.IntRange(1, 50).Draw(t, "rate"),
			Warmup:   time.Duration(rapid.IntRange(0, 3000).Draw(t, "warmupMs")) * time.Millisecond,
			Duration: time.Duration(rapid.IntRange(1, 5000).Draw(t, "durationMs")) * time.Millisecond,
		}
		per := time.Duration(rapid.IntRange(1, 3000).Draw(t, "perMs")) * time.Millisecond
		if rapid.Bool().Draw(t, "toggle") {
			g.Toggle = true
			g.Slot = time.Duration(rapid.IntRange(1, 2000).Draw(t, "slotMs")) * time.Millisecond
		}
		from, end := start.Add(g.Warmup), start.Add(g.Warmup+g.Duration)
		i := int64(rapid.IntRange(0, 400).Draw(t, "i"))
		var want int64
		for j := i; ; j++ {
			off := time.Duration(j) * per / time.Duration(g.Rate)
			if got := dueOffset(j, per, g.Rate); got != off {
				t.Fatalf("dueOffset(%d) = %v, want %v", j, got, off)
			}
			due := start.Add(off)
			if !due.Before(end) {
				break
			}
			if g.Toggle && !SlotOn(SlotIndex(due.Sub(from), g.Slot)) {
				continue
			}
			if !due.Before(from) {
				want++
			}
		}
		if got := g.unsent(i, start, from, end, per); got != want {
			t.Fatalf("unsent(%d) = %d, want %d", i, got, want)
		}
	})
}
