package metrics

import (
	"context"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/shirou/gopsutil/v4/cpu"
	"github.com/shirou/gopsutil/v4/disk"
	"github.com/shirou/gopsutil/v4/host"
	"github.com/shirou/gopsutil/v4/load"
	"github.com/shirou/gopsutil/v4/mem"
	"github.com/shirou/gopsutil/v4/net"
	"github.com/shirou/gopsutil/v4/sensors"
)

type DiskVolume struct {
	Mount       string   `json:"mount"`
	Device      string   `json:"device"`
	FSType      string   `json:"fstype"`
	UsedBytes   uint64   `json:"used_bytes"`
	TotalBytes  uint64   `json:"total_bytes"`
	UsedPercent float64  `json:"used_percent"`
	Health      string   `json:"health,omitempty"`
	TempC       *float64 `json:"temp_c,omitempty"`
}

type SystemInfo struct {
	OS             string `json:"os,omitempty"`
	Platform       string `json:"platform,omitempty"`
	Kernel         string `json:"kernel,omitempty"`
	CPUModel       string `json:"cpu_model,omitempty"`
	CPUCores       int    `json:"cpu_cores,omitempty"`
	SwapUsedBytes  uint64 `json:"swap_used_bytes"`
	SwapTotalBytes uint64 `json:"swap_total_bytes"`
}

type Snapshot struct {
	Timestamp        string       `json:"timestamp"`
	Hostname         string       `json:"hostname"`
	CPUPercent       float64      `json:"cpu_percent"`
	CPUTempC         *float64     `json:"cpu_temp_c,omitempty"`
	Load1            *float64     `json:"load_1,omitempty"`
	Load5            *float64     `json:"load_5,omitempty"`
	Load15           *float64     `json:"load_15,omitempty"`
	RAMUsedBytes     uint64       `json:"ram_used_bytes"`
	RAMTotalBytes    uint64       `json:"ram_total_bytes"`
	DiskUsedBytes    uint64       `json:"disk_used_bytes"`
	DiskTotalBytes   uint64       `json:"disk_total_bytes"`
	NetRxBytesPerSec *uint64      `json:"net_rx_bytes_per_sec,omitempty"`
	NetTxBytesPerSec *uint64      `json:"net_tx_bytes_per_sec,omitempty"`
	UptimeSeconds    *uint64      `json:"uptime_seconds,omitempty"`
	Disks            []DiskVolume `json:"disks,omitempty"`
	System           *SystemInfo  `json:"system,omitempty"`
}

type Collector struct {
	diskPath string

	mu         sync.Mutex
	lastNetAt  time.Time
	lastRx     uint64
	lastTx     uint64
	hasLastNet bool
}

func NewCollector(diskPath string) *Collector {
	if diskPath == "" {
		diskPath = "/"
	}
	return &Collector{diskPath: diskPath}
}

func (c *Collector) Collect(ctx context.Context) (Snapshot, error) {
	hostname, _ := os.Hostname()
	snap := Snapshot{
		Timestamp: time.Now().UTC().Format(time.RFC3339),
		Hostname:  hostname,
	}

	if pcts, err := cpu.PercentWithContext(ctx, 200*time.Millisecond, false); err == nil && len(pcts) > 0 {
		snap.CPUPercent = math.Round(pcts[0]*10) / 10
	}

	if vm, err := mem.VirtualMemoryWithContext(ctx); err == nil && vm != nil {
		snap.RAMUsedBytes = vm.Used
		snap.RAMTotalBytes = vm.Total
	}

	if du, err := disk.UsageWithContext(ctx, c.diskPath); err == nil && du != nil {
		snap.DiskUsedBytes = du.Used
		snap.DiskTotalBytes = du.Total
	}

	if avg, err := load.AvgWithContext(ctx); err == nil && avg != nil {
		l1, l5, l15 := avg.Load1, avg.Load5, avg.Load15
		snap.Load1, snap.Load5, snap.Load15 = &l1, &l5, &l15
	}

	if up, err := host.UptimeWithContext(ctx); err == nil {
		snap.UptimeSeconds = &up
	}

	nvmeTemps := map[string]float64{}
	if temps, err := sensors.TemperaturesWithContext(ctx); err == nil {
		for _, t := range temps {
			if t.Temperature > 0 && t.Temperature < 130 {
				key := strings.ToLower(t.SensorKey)
				if snap.CPUTempC == nil && (strings.Contains(key, "cpu") || strings.Contains(key, "core") || strings.Contains(key, "package") || strings.Contains(key, "thermal")) {
					val := math.Round(t.Temperature*10) / 10
					snap.CPUTempC = &val
				}
				if strings.Contains(key, "nvme") || strings.Contains(key, "drivetemp") {
					nvmeTemps[key] = math.Round(t.Temperature*10) / 10
				}
			}
		}
	}

	if counters, err := net.IOCountersWithContext(ctx, false); err == nil && len(counters) > 0 {
		now := time.Now()
		rxTotal := counters[0].BytesRecv
		txTotal := counters[0].BytesSent

		c.mu.Lock()
		if c.hasLastNet {
			dt := now.Sub(c.lastNetAt).Seconds()
			if dt > 0.05 && rxTotal >= c.lastRx && txTotal >= c.lastTx {
				rxRate := uint64(float64(rxTotal-c.lastRx) / dt)
				txRate := uint64(float64(txTotal-c.lastTx) / dt)
				snap.NetRxBytesPerSec = &rxRate
				snap.NetTxBytesPerSec = &txRate
			}
		}
		c.lastNetAt = now
		c.lastRx = rxTotal
		c.lastTx = txTotal
		c.hasLastNet = true
		c.mu.Unlock()
	}

	snap.Disks = collectDisks(ctx, nvmeTemps)
	snap.System = collectSystemInfo(ctx)

	return snap, nil
}

func collectDisks(ctx context.Context, sensorTemps map[string]float64) []DiskVolume {
	parts, err := disk.PartitionsWithContext(ctx, false)
	if err != nil {
		return nil
	}
	seenDevice := map[string]bool{}
	var vols []DiskVolume
	for _, p := range parts {
		if !strings.HasPrefix(p.Device, "/dev/") {
			continue
		}
		if strings.HasPrefix(p.Mountpoint, "/snap") || strings.HasPrefix(p.Mountpoint, "/boot/efi") {
			continue
		}
		if seenDevice[p.Device] {
			continue
		}
		du, err := disk.UsageWithContext(ctx, p.Mountpoint)
		if err != nil || du == nil || du.Total < 100*1024*1024 {
			continue
		}
		seenDevice[p.Device] = true

		health, temp := probeDiskHealth(ctx, p.Device, sensorTemps)
		vols = append(vols, DiskVolume{
			Mount:       p.Mountpoint,
			Device:      p.Device,
			FSType:      p.Fstype,
			UsedBytes:   du.Used,
			TotalBytes:  du.Total,
			UsedPercent: math.Round(du.UsedPercent*10) / 10,
			Health:      health,
			TempC:       temp,
		})
	}
	return vols
}

func probeDiskHealth(ctx context.Context, device string, sensorTemps map[string]float64) (string, *float64) {
	baseDev := baseBlockDevice(device)
	var tempPtr *float64
	for k, v := range sensorTemps {
		if strings.Contains(k, "nvme") && strings.Contains(baseDev, "nvme") {
			val := v
			tempPtr = &val
			break
		}
	}

	// Optional lightweight smartctl health check if installed
	if smartPath, err := exec.LookPath("smartctl"); err == nil {
		tctx, cancel := context.WithTimeout(ctx, 1500*time.Millisecond)
		defer cancel()
		out, err := exec.CommandContext(tctx, smartPath, "-H", "-A", baseDev).CombinedOutput()
		text := string(out)
		if err == nil || strings.Contains(text, "PASSED") || strings.Contains(text, "OK") {
			if tempPtr == nil {
				for _, line := range strings.Split(text, "\n") {
					if strings.Contains(line, "Temperature:") || strings.Contains(line, "Temperature_Celsius") {
						for _, f := range strings.Fields(line) {
							if v, err := strconv.ParseFloat(f, 64); err == nil && v >= 15 && v <= 95 {
								val := v
								tempPtr = &val
								break
							}
						}
					}
				}
			}
			if strings.Contains(text, "PASSED") || strings.Contains(text, "OK") {
				return "PASSED", tempPtr
			}
			if strings.Contains(text, "FAILED") {
				return "FAILED", tempPtr
			}
		}
	}
	return "", tempPtr
}

func baseBlockDevice(dev string) string {
	name := filepath.Base(dev)
	if strings.HasPrefix(name, "nvme") {
		if idx := strings.LastIndex(name, "p"); idx > 4 {
			return "/dev/" + name[:idx]
		}
		return dev
	}
	trimmed := strings.TrimRight(name, "0123456789")
	if trimmed != "" {
		return "/dev/" + trimmed
	}
	return dev
}

func collectSystemInfo(ctx context.Context) *SystemInfo {
	sys := &SystemInfo{}
	if hi, err := host.InfoWithContext(ctx); err == nil && hi != nil {
		sys.OS = hi.OS
		sys.Platform = strings.TrimSpace(hi.Platform + " " + hi.PlatformVersion)
		sys.Kernel = hi.KernelVersion
	}
	if infos, err := cpu.InfoWithContext(ctx); err == nil && len(infos) > 0 {
		sys.CPUModel = strings.TrimSpace(infos[0].ModelName)
	}
	if cores, err := cpu.CountsWithContext(ctx, true); err == nil {
		sys.CPUCores = cores
	}
	if sw, err := mem.SwapMemoryWithContext(ctx); err == nil && sw != nil {
		sys.SwapUsedBytes = sw.Used
		sys.SwapTotalBytes = sw.Total
	}
	return sys
}
