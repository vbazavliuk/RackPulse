<p align="center">
  <img src="assets/icon.png" width="112" alt="RackPulse icon" />
</p>

<h1 align="center">RackPulse</h1>

<p align="center">
  <strong>Open-source, privacy-first server monitoring widgets and macOS Menu Bar app for iOS, iPadOS, and macOS.</strong><br/>
  Small, Medium &amp; Large widgets · Multi-widget presets · Live Swift Charts · Safe Reboot &amp; Shutdown · Ultra-lightweight Go agent (~10 MB RAM)
</p>

<p align="center">
  <img src="assets/hero-banner.jpg" alt="RackPulse Showcase — macOS Widgets and Live Charts" width="100%" />
</p>

---

## Why RackPulse?

- **Zero cloud, zero accounts, zero telemetry** — your server list stays locally on your device, and credentials stay in Apple Keychain / `0600` local storage.
- **No \$99/year Apple Developer subscription required**:
  - **macOS**: Download the ready-to-run `RackPulse-v0.1.0-macOS.dmg` from Releases (or build locally for free forever).
  - **iPhone (Zero-Expiry)**: Use the bundled [`ios-scriptable/`](ios-scriptable/) widget with the free **Scriptable** App Store app + Apple Shortcuts — works forever with no 7-day sideload expiry.
  - **iPhone (Full Native WidgetKit)**: Build or sideload the universal SwiftUI app via Xcode or SideStore.

---

## Features

### Native Widgets (Small, Medium, Large) & Multi-Widget Presets
- **Multi-Widget Presets**: Create unlimited visual presets (for example, *Main* with CPU/RAM/Disk and *Network* with Network + Ping) and assign a different preset & server to every widget instance via **Edit Widget**.
- **4 Graphic Styles**: **Numbers**, **Progress Bars**, **Circular Rings**, and **Mini Sparklines** — any subset of metrics (even Network-only!) renders cleanly in Small, Medium, and Large.
- **Adaptive Buttons**: Independently toggle **Refresh**, **Ping / Internet Test**, **Reboot**, and **Shutdown** — plus a **Compact Corner Buttons** mode that moves all action buttons into circular corner icons so charts & rings automatically expand.
- **Live Ping & Internet Badge**: Tap **Ping** directly on the widget to measure both server latency and the server's outbound internet connectivity (`1.1.1.1` / `8.8.8.8`), displayed immediately in the widget header.
- **Interactive Multi-Server Picker**: Switch servers directly inside the widget (`Select → Confirm`) or via Edit Widget.

### Interactive Dashboard (`Swift Charts`) & macOS Menu Bar
- **Tap any widget** to jump straight to that server's live dashboard.
- **Scrubbable Live Graphs**: Hover or drag across **CPU, RAM, CPU Temperature, and Network RX/TX** charts with `15m / 1h / 6h / 24h` windows, exact timestamps, and `min / avg / max` stats.
- **Multi-Disk & S.M.A.R.T. Health**: Aggregate usage across all mounted disks by default, expandable per-volume details (device, filesystem, free/used/total, SMART status & NVMe temp), and 1-click **Pin to Widget** (`📌`) for any specific mount point.
- **Dual-Click macOS Menu Bar**: Left-click opens a live mini-widget popover; right-click opens a native context menu (Open, Settings, Refresh, **Launch at Login**, Quit). Optional — disable in Settings if you only want Desktop widgets.
- **Clean Dock**: Hides from Dock and `⌘Tab` when closed (`LSUIElement`), appearing only when the main window or Settings Studio is open.
- **Split-View Settings Studio**: Scrollable settings on the left, fixed live Small/Medium/Large widget preview on the right before you hit **Apply**.
- **4 Languages**: `English`, `Русский`, `Українська`, `Deutsch`.

### Safe Power Controls (Per-Server Policy)
- **2-Step In-Widget (`Arm → Confirm`, 8s TTL)**: First tap arms the button into a red/orange confirmation bar; second tap within 8 seconds executes. Accidental taps never reboot your server.
- **Face ID / Touch ID**: Opens an authenticated confirmation sheet in the app.
- **Read-Only**: Hides all power controls for critical hosts.

---

## Architecture & Hybrid Backends

<p align="center">
  <img src="assets/architecture.jpg" alt="RackPulse Architecture — rackpulse-agent, Tailscale/LAN/SSH, Apple Widgets" width="100%" />
</p>

RackPulse supports **5 backends** out of the box:
1. **`rackpulse-agent`** *(Recommended)* — our tiny Go daemon with REST JSON API, 24h RAM history, internet ping test, multi-disk + SMART health, opt-in power controls, and terminal QR pairing.
2. **SSH (Agentless)** — zero server setup; collects `/proc` telemetry and executes `reboot`/`shutdown` over SSH (with in-app Ed25519 key generator).
3. **Glances API** (`/api/4/all`)
4. **Beszel Hub API** (PocketBase `/api/collections/systems/records/...`)
5. **Netdata API** (`/api/v1/allmetrics`)

And **4 ways to add servers**: Manual Setup, Terminal QR Code / `rackpulse://add` URI, LAN **Bonjour/mDNS** auto-discovery, and **Tailscale API** device import.

---

## Server Agent (`rackpulse-agent`) Documentation

`rackpulse-agent` is a single static Go binary (~10 MB RAM, zero external DB) located in [`agent/`](agent/).

### Option A: Bare-Metal Linux `systemd` *(Recommended — Full Telemetry + Reboot/Shutdown)*
```bash
git clone https://github.com/vbazavliuk/RackPulse.git
cd RackPulse/agent

# Build static binary via Docker (no local Go required)
docker build -t rackpulse-agent:latest .
cid=$(docker create rackpulse-agent:latest)
docker cp "$cid:/usr/local/bin/rackpulse-agent" /tmp/rackpulse-agent
docker rm "$cid"
sudo install -m 0755 /tmp/rackpulse-agent /usr/local/bin/rackpulse-agent

# Configure token & opt-in power controls
sudo mkdir -p /opt/stacks/rackpulse
TOKEN=$(openssl rand -hex 32)
printf "RACKPULSE_LISTEN=:7311\nRACKPULSE_TOKEN=%s\nRACKPULSE_ALLOW_POWER=true\n" "$TOKEN" | sudo tee /opt/stacks/rackpulse/.env >/dev/null
sudo chmod 600 /opt/stacks/rackpulse/.env

# Install & start systemd service
sudo cp rackpulse-agent.service /etc/systemd/system/rackpulse-agent.service
sudo sed -i 's|^Environment=.*||g; s|\[Service\]|[Service]\nEnvironmentFile=/opt/stacks/rackpulse/.env|' /etc/systemd/system/rackpulse-agent.service
sudo systemctl daemon-reload
sudo systemctl enable --now rackpulse-agent

# Print pairing QR code & URI in terminal
source /opt/stacks/rackpulse/.env
rackpulse-agent pair --token "$RACKPULSE_TOKEN"
```

### Option B: Docker Compose *(Quick Metrics-Only Deployment)*
```bash
cd agent
echo "RACKPULSE_TOKEN=$(openssl rand -hex 32)" > .env
docker compose up -d
docker compose exec rackpulse-agent rackpulse-agent pair
```

### Agent HTTP API Reference
All protected endpoints require `Authorization: Bearer <RACKPULSE_TOKEN>` (verified with constant-time comparison).

| Method & Path | Auth | Description |
|---|---|---|
| `GET /v1/health` | Public | Liveness check (`status`, `version`, `allow_power`) |
| `GET /v1/metrics` | Bearer | Live CPU %, Temp, Load 1/5/15, RAM, Disks + SMART health, Network RX/TX, Uptime, OS/Kernel/Swap |
| `GET /v1/history?window=15m\|1h\|6h\|24h&max=120` | Bearer | Downsampled time-series from the in-memory 24h ring buffer (sampled every 15s) |
| `GET /v1/nettest` | Bearer | Checks outbound server internet connectivity (`1.1.1.1:443` / `8.8.8.8:53`) and latency in ms |
| `POST /v1/power/reboot` | Bearer + `--allow-power` | Returns `202 Accepted` and initiates `systemctl reboot` after 500ms |
| `POST /v1/power/shutdown` | Bearer + `--allow-power` | Returns `202 Accepted` and initiates `systemctl poweroff` after 500ms |

### Environment Variables
| Variable | Default | Description |
|---|---|---|
| `RACKPULSE_LISTEN` | `:7311` | Bind address & port (works seamlessly over Tailscale or LAN) |
| `RACKPULSE_TOKEN` | *(auto-generated)* | 64-char hex Bearer authentication token |
| `RACKPULSE_DISK_PATH` | `/` | Primary root mount path |
| `RACKPULSE_ALLOW_POWER` | `false` | Must be `true` to allow `/v1/power/reboot` and `/v1/power/shutdown` |

---

## Installing the App

### macOS (Prebuilt Release or Source)
1. **Prebuilt**: Download `RackPulse-v0.1.0-macOS.dmg` from [GitHub Releases](https://github.com/vbazavliuk/RackPulse/releases), drag **RackPulse** to **Applications**, and open it. *(If macOS Gatekeeper warns about an ad-hoc open-source build, right-click → Open or run `xattr -cr /Applications/RackPulse.app`.)*
2. **From Source**:
   ```bash
   brew install xcodegen
   make xcodegen
   xcodebuild -project RackPulse.xcodeproj -scheme RackPulse -configuration Release -destination "platform=macOS" CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO build
   ```

### iPhone (Zero-Expiry via Scriptable)
See [`ios-scriptable/README.md`](ios-scriptable/README.md) for the 2-minute setup with **Scriptable** and **Apple Shortcuts**.

## License

MIT — see [LICENSE](LICENSE).
