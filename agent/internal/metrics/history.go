package metrics

import (
	"context"
	"math"
	"sync"
	"time"
)

type HistoryPoint struct {
	Timestamp        string   `json:"timestamp"`
	CPUPercent       float64  `json:"cpu_percent"`
	RAMPercent       float64  `json:"ram_percent"`
	DiskPercent      float64  `json:"disk_percent"`
	CPUTempC         *float64 `json:"cpu_temp_c,omitempty"`
	NetRxBytesPerSec *uint64  `json:"net_rx_bytes_per_sec,omitempty"`
	NetTxBytesPerSec *uint64  `json:"net_tx_bytes_per_sec,omitempty"`
}

type HistoryBuffer struct {
	mu       sync.RWMutex
	capacity int
	points   []HistoryPoint
}

func NewHistoryBuffer(capacity int) *HistoryBuffer {
	if capacity <= 0 {
		capacity = 5760 // 24h at 15s interval
	}
	return &HistoryBuffer{
		capacity: capacity,
		points:   make([]HistoryPoint, 0, capacity),
	}
}

func (h *HistoryBuffer) AddFromSnapshot(s Snapshot) {
	ramPct := 0.0
	if s.RAMTotalBytes > 0 {
		ramPct = math.Round((float64(s.RAMUsedBytes)/float64(s.RAMTotalBytes))*1000) / 10
	}
	diskPct := 0.0
	if s.DiskTotalBytes > 0 {
		diskPct = math.Round((float64(s.DiskUsedBytes)/float64(s.DiskTotalBytes))*1000) / 10
	}
	pt := HistoryPoint{
		Timestamp:        s.Timestamp,
		CPUPercent:       s.CPUPercent,
		RAMPercent:       ramPct,
		DiskPercent:      diskPct,
		CPUTempC:         s.CPUTempC,
		NetRxBytesPerSec: s.NetRxBytesPerSec,
		NetTxBytesPerSec: s.NetTxBytesPerSec,
	}

	h.mu.Lock()
	defer h.mu.Unlock()
	if len(h.points) >= h.capacity {
		copy(h.points, h.points[1:])
		h.points[len(h.points)-1] = pt
	} else {
		h.points = append(h.points, pt)
	}
}

func (h *HistoryBuffer) Query(window time.Duration, maxPoints int) []HistoryPoint {
	h.mu.RLock()
	defer h.mu.RUnlock()

	if len(h.points) == 0 {
		return []HistoryPoint{}
	}
	cutoff := time.Now().UTC().Add(-window)
	var filtered []HistoryPoint
	for _, p := range h.points {
		if t, err := time.Parse(time.RFC3339, p.Timestamp); err == nil && !t.Before(cutoff) {
			filtered = append(filtered, p)
		}
	}
	if maxPoints <= 0 || len(filtered) <= maxPoints {
		return filtered
	}
	// Uniform downsampling so charts & widget sparklines stay crisp and lightweight
	step := float64(len(filtered)) / float64(maxPoints)
	out := make([]HistoryPoint, 0, maxPoints)
	for i := 0; i < maxPoints; i++ {
		idx := int(float64(i) * step)
		if idx >= len(filtered) {
			idx = len(filtered) - 1
		}
		out = append(out, filtered[idx])
	}
	return out
}

func (h *HistoryBuffer) StartSampling(ctx context.Context, collector *Collector, interval time.Duration) {
	if interval <= 0 {
		interval = 15 * time.Second
	}
	// Seed initial point immediately
	if snap, err := collector.Collect(ctx); err == nil {
		h.AddFromSnapshot(snap)
	}
	ticker := time.NewTicker(interval)
	go func() {
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				if snap, err := collector.Collect(ctx); err == nil {
					h.AddFromSnapshot(snap)
				}
			}
		}
	}()
}
