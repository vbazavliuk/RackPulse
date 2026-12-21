package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/mdp/qrterminal/v3"
	"github.com/vbazavliuk/RackPulse/agent/internal/auth"
	"github.com/vbazavliuk/RackPulse/agent/internal/metrics"
	"github.com/vbazavliuk/RackPulse/agent/internal/power"
)

const version = "0.2.1"

func main() {
	if len(os.Args) > 1 && os.Args[1] == "pair" {
		runPairCommand(os.Args[2:])
		return
	}

	var (
		listenAddr = flag.String("listen", envOr("RACKPULSE_LISTEN", ":7311"), "HTTP listen address")
		token      = flag.String("token", os.Getenv("RACKPULSE_TOKEN"), "Bearer auth token (generated if empty)")
		diskPath   = flag.String("disk", envOr("RACKPULSE_DISK_PATH", "/"), "Mount path for disk metrics")
		allowPower = flag.Bool("allow-power", envBool("RACKPULSE_ALLOW_POWER"), "Allow /v1/power/reboot and /v1/power/shutdown")
	)
	flag.Parse()

	activeToken := strings.TrimSpace(*token)
	if activeToken == "" {
		generated, err := auth.GenerateToken()
		if err != nil {
			log.Fatalf("failed to generate token: %v", err)
		}
		activeToken = generated
		log.Printf("No RACKPULSE_TOKEN provided. Generated ephemeral token: %s", activeToken)
		log.Printf("Tip: persist it via RACKPULSE_TOKEN or run `rackpulse-agent pair --token %s`", activeToken)
	}

	collector := metrics.NewCollector(*diskPath)
	history := metrics.NewHistoryBuffer(5760)
	sampleCtx, cancelSampling := context.WithCancel(context.Background())
	defer cancelSampling()
	history.StartSampling(sampleCtx, collector, 15*time.Second)

	powerCtrl := power.NewController(*allowPower, nil)

	mux := http.NewServeMux()
	mux.HandleFunc("GET /v1/health", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"status":      "ok",
			"version":     version,
			"allow_power": *allowPower,
		})
	})

	protected := http.NewServeMux()
	protected.HandleFunc("GET /v1/metrics", func(w http.ResponseWriter, r *http.Request) {
		snap, err := collector.Collect(r.Context())
		if err != nil {
			writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
			return
		}
		writeJSON(w, http.StatusOK, snap)
	})

	protected.HandleFunc("GET /v1/history", func(w http.ResponseWriter, r *http.Request) {
		winStr := r.URL.Query().Get("window")
		window := time.Hour
		switch winStr {
		case "15m":
			window = 15 * time.Minute
		case "1h", "":
			window = time.Hour
		case "6h":
			window = 6 * time.Hour
		case "24h":
			window = 24 * time.Hour
		}
		maxPts := 120
		if qMax := r.URL.Query().Get("max"); qMax != "" {
			if n, err := strconv.Atoi(qMax); err == nil && n > 5 && n <= 600 {
				maxPts = n
			}
		}
		points := history.Query(window, maxPts)
		writeJSON(w, http.StatusOK, map[string]any{
			"window": winStr,
			"points": points,
		})
	})

	protected.HandleFunc("GET /v1/nettest", func(w http.ResponseWriter, r *http.Request) {
		target := "1.1.1.1:443"
		start := time.Now()
		conn, err := net.DialTimeout("tcp", target, 2*time.Second)
		if err != nil {
			target = "8.8.8.8:53"
			start = time.Now()
			conn, err = net.DialTimeout("tcp", target, 2*time.Second)
		}
		if err != nil {
			writeJSON(w, http.StatusOK, map[string]any{
				"internet_ok": false,
				"latency_ms":  0,
				"target":      target,
				"error":       err.Error(),
			})
			return
		}
		_ = conn.Close()
		writeJSON(w, http.StatusOK, map[string]any{
			"internet_ok": true,
			"latency_ms":  time.Since(start).Milliseconds(),
			"target":      target,
		})
	})

	protected.HandleFunc("POST /v1/power/reboot", func(w http.ResponseWriter, r *http.Request) {
		handlePower(w, "reboot", powerCtrl.IsAllowed(), powerCtrl.Reboot)
	})

	protected.HandleFunc("POST /v1/power/shutdown", func(w http.ResponseWriter, r *http.Request) {
		handlePower(w, "shutdown", powerCtrl.IsAllowed(), powerCtrl.Shutdown)
	})

	mux.Handle("/v1/metrics", auth.Middleware(activeToken, protected))
	mux.Handle("/v1/history", auth.Middleware(activeToken, protected))
	mux.Handle("/v1/nettest", auth.Middleware(activeToken, protected))
	mux.Handle("/v1/power/", auth.Middleware(activeToken, protected))

	srv := &http.Server{
		Addr:              *listenAddr,
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
	}

	go func() {
		log.Printf("rackpulse-agent %s listening on %s (allow-power=%v)", version, *listenAddr, *allowPower)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("http server error: %v", err)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = srv.Shutdown(ctx)
}

func handlePower(w http.ResponseWriter, action string, allowed bool, fn func(context.Context) error) {
	if !allowed {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": power.ErrPowerDisabled.Error()})
		return
	}
	writeJSON(w, http.StatusAccepted, map[string]string{"status": action + "_initiated"})
	go func() {
		time.Sleep(500 * time.Millisecond)
		if err := fn(context.Background()); err != nil {
			log.Printf("power action %s failed: %v", action, err)
		}
	}()
}

func runPairCommand(args []string) {
	fs := flag.NewFlagSet("pair", flag.ExitOnError)
	hostFlag := fs.String("host", detectPrimaryIP(), "Server IP or domain reachable from iPhone/Mac")
	portFlag := fs.Int("port", envInt("RACKPULSE_PORT", 7311), "Agent port")
	nameFlag := fs.String("name", detectHostname(), "Display name in RackPulse")
	tokenFlag := fs.String("token", os.Getenv("RACKPULSE_TOKEN"), "Bearer token")
	tlsFlag := fs.Bool("tls", false, "Use HTTPS")
	_ = fs.Parse(args)

	tok := strings.TrimSpace(*tokenFlag)
	if tok == "" {
		var err error
		tok, err = auth.GenerateToken()
		if err != nil {
			log.Fatalf("token generation failed: %v", err)
		}
		fmt.Printf("Generated new token (set RACKPULSE_TOKEN=%s in your service/compose):\n\n", tok)
	}

	q := url.Values{}
	q.Set("v", "1")
	q.Set("name", *nameFlag)
	q.Set("host", *hostFlag)
	q.Set("port", strconv.Itoa(*portFlag))
	q.Set("type", "agent")
	q.Set("token", tok)
	if *tlsFlag {
		q.Set("tls", "1")
	}

	uri := "rackpulse://add?" + q.Encode()
	fmt.Println("Scan this QR code in RackPulse (iOS) or copy the URI into RackPulse (macOS):")
	fmt.Println()
	qrterminal.GenerateHalfBlock(uri, qrterminal.L, os.Stdout)
	fmt.Println()
	fmt.Println("Pairing URI:", uri)
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func envOr(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func envBool(key string) bool {
	v := strings.ToLower(strings.TrimSpace(os.Getenv(key)))
	return v == "1" || v == "true" || v == "yes"
}

func envInt(key string, fallback int) int {
	if v, err := strconv.Atoi(strings.TrimSpace(os.Getenv(key))); err == nil {
		return v
	}
	return fallback
}

func detectHostname() string {
	h, err := os.Hostname()
	if err != nil || h == "" {
		return "linux-server"
	}
	return h
}

func detectPrimaryIP() string {
	conn, err := net.Dial("udp", "8.8.8.8:80")
	if err != nil {
		return "127.0.0.1"
	}
	defer conn.Close()
	if addr, ok := conn.LocalAddr().(*net.UDPAddr); ok {
		return addr.IP.String()
	}
	return "127.0.0.1"
}
