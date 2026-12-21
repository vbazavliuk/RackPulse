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
  - **macOS**: Download the ready-to-run `RackPulse-v0.2.0-macOS.dmg` from Releases (or build locally for free forever).
  - **iPhone (Zero-Expiry)**: Use the bundled [`ios-scriptable/`](ios-scriptable/) widget with the free **Scriptable** App Store app + Apple Shortcuts — works forever with no 7-day sideload expiry.
  - **iPhone (Full Native WidgetKit)**: Build or sideload the universal SwiftUI app via Xcode or SideStore.

---

## Features

### Native Widgets (Small, Medium, Large) & Multi-Widget Presets
- **Multi-Widget Presets**: Create unlimited visual presets (for example, *Main* with CPU/RAM/Disk and *Network* with Network + Ping) and assign a different preset & server to every widget instance via **Edit Widget**.
- **4 Graphic Styles & 4 Themes**: **Numbers**, **Progress Bars**, **Circular Rings**, and **Mini Sparklines** paired with **Obsidian Emerald**, **Apple Native**, **OLED Black**, and **Amber Terminal** themes (with matching vibrant gradients and rim glow).
- **Custom Metric Order & Units**: Reorder metrics (`↑` / `↓`) per preset, choose `°C / °F`, `MB/s / Mbps`, and select **Ping Display Mode** (*Internet only*, *Server only*, or *Both*).
- **Adaptive Buttons**: Independently toggle **Refresh**, **Ping / Internet Test**, **Reboot**, and **Shutdown** — plus a **Compact Corner Buttons** mode that moves all action buttons into circular corner icons so charts & rings automatically expand.
- **Live Ping & Internet Badge**: Tap **Ping** directly on the widget to measure both server latency and the server's outbound internet connectivity (`1.1.1.1` / `8.8.8.8`), displayed immediately in the widget header.
- **Interactive Multi-Server Picker**: Switch servers directly inside the widget (`Select → Confirm`) or via Edit Widget.

### Interactive Dashboard (`Swift Charts`) & macOS Menu Bar
- **Tap any widget** to jump straight to that server's live dashboard.
- **Scrubbable Live Graphs**: Hover or drag across smooth monotone **CPU, RAM, Disk, CPU Temperature, and Network RX/TX** charts with `15m / 1h / 6h / 24h` windows, exact timestamps, and `min / avg / max` stats.
- **Multi-Disk & S.M.A.R.T. Health**: Aggregate usage across all mounted disks by default, expandable per-volume details (device, filesystem, free/used/total, SMART status & NVMe temp), and 1-click **Pin to Widget** (`📌`) for any specific mount point.
- **Dual-Click macOS Menu Bar**: Left-click opens a live mini-widget popover; right-click opens a native context menu (Open, Settings, Refresh, **Launch at Login**, Quit). Optional — disable in Settings if you only want Desktop widgets.
- **Threshold Alerts & JSON Backup**: Local notifications when CPU / RAM / Disk / Temperature exceed your thresholds (or when a server goes offline), plus one-click Export / Import of all server profiles & presets.
- **Clean Dock**: Hides from Dock and `⌘Tab` when closed (`LSUIElement`), appearing only when the main window or Settings Studio is open.
- **Split Settings Studio (Widget | App)**: Dedicated **Widget** tab (presets, style, theme, metrics, live Small/Medium/Large preview) and **App** tab (**Quick Actions**, language, refresh interval, units, alerts, Menu Bar, JSON backup).
- **Background & Power-Transition Auto-Refresh**: Background polling keeps metrics fresh even when the main window is closed (`LSUIElement` / Menu Bar mode). After **Wake-on-LAN**, **Reboot**, or **Shutdown**, the app automatically switches to fast **5s** polling (90–120s window) and the widget timeline refreshes every **10s** until the expected state is reached.
- **App-Only Quick Actions & Custom SSH Commands**: Configurable inside **Settings → App**: **SSH Terminal** (native `ssh://`), **Copy IP**, **Copy MAC**, **Open Web UI**, **Restart Agent**, **Docker Status**, **Error Logs**, **Disk Cleanup**, **Check Updates**, plus unlimited **custom SSH buttons**. Never clutters your widgets.
- **Always-Visible App Controls**: Inside the app and Menu Bar, **Refresh**, **Ping**, and **Wake Server** (when offline with MAC) are always visible — independent of widget button toggles — while **Reboot** and **Shutdown** are hidden only for `read-only` servers.
- **Per-Server Connection Fields**: Editable **SSH User**, **Web UI URL**, and **MAC Address** directly in the server's **Connection** card.
- **4 Languages**: `English`, `Русский`, `Українська`, `Deutsch`.

### Safe Power Controls & Offline Wake-on-LAN
- **2-Step In-Widget (`Arm → Confirm`, 8s TTL)**: First tap arms the button into a full-widget confirmation screen; second tap within 8 seconds executes. Accidental taps never reboot your server.
- **Face ID / Touch ID**: Opens an authenticated confirmation sheet in the app.
- **Read-Only**: Hides all power controls for critical hosts.
- **Smart Wake-on-LAN (WoL)**: Hidden while the server is online; automatically appears as a full-card **Wake Server** button on the widget (and full-width in the app) only when the server is offline and has a MAC address configured.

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

## Wake-on-LAN (WoL): How It Works, Setup & Caveats

RackPulse includes built-in **Wake-on-LAN** to power on an offline server directly from the Desktop Widget or the App.

### How It Works in RackPulse
- When you tap **Wake Server**, RackPulse constructs a standard **102-byte Magic Packet** (`6 × 0xFF` followed by `16 × MAC address`) and broadcasts it over **UDP port `9`** (`255.255.255.255:9` with `SO_BROADCAST`).
- **Smart visibility**: The **Wake Server** button is intentionally **hidden while the server is online**. It automatically appears as a full-card button on the widget (and full-width in the app) **only when the server is Offline** *and* a valid MAC address (`AA:BB:CC:DD:EE:FF`) is configured in that server's settings.

### Important Caveats & Why WoL Might Not Work

> [!WARNING]
> Wake-on-LAN is a **Layer 2 (local Ethernet)** hardware feature, not an internet/VPN protocol. Please check every requirement below before relying on it:

1. **Same Local Network (LAN) Only — Does NOT Work Over Tailscale / VPN / Internet**
   - Magic Packets are Layer 2 broadcast frames. Routers and VPN tunnels (Tailscale, WireGuard, OpenVPN) **do not forward** `255.255.255.255` broadcasts across subnets.
   - Your Mac/iPhone **must be connected to the same local LAN/Wi-Fi** as the server when tapping **Wake Server**.
   - *Remote wake workaround*: If you are away from home, wake the server via your router's built-in WoL page (e.g., MikroTik, OpenWrt, UniFi, ASUS, Fritz!Box) or via another always-on LAN device (like a Raspberry Pi) over Tailscale/SSH: `wakeonlan AA:BB:CC:DD:EE:FF`.

2. **Use a Static / Hardcoded LAN IP (DHCP Reservation) + Wired Ethernet MAC**
   - Always configure a **Static DHCP Lease** (or hardcoded static IP, e.g. `192.168.1.110`) on your router for the server's Ethernet MAC address. While the Magic Packet itself targets the MAC address, a fixed LAN IP ensures RackPulse and your router can reliably reach the server immediately after boot and avoids ARP/subnet issues.
   - **Wired Ethernet is required**: Almost all Wi-Fi cards power down completely in S5 (shutdown) state and ignore Magic Packets. Use the MAC address of your wired NIC (`enp*` / `eth*`), **not** `wlan0`, `docker0`, or `tailscale0`.

3. **macOS & iOS Local Network Permission Is Required**
   - On macOS Sequoia (15+) and iOS 17+, the OS blocks UDP broadcasts (`SO_BROADCAST`) unless the app has **Local Network** permission.
   - If WoL fails silently on macOS, open **System Settings → Privacy & Security → Local Network** and make sure **RackPulse** is toggled **ON** (then restart RackPulse).

4. **BIOS / UEFI & Power State Gotchas**
   - Enable **Wake on PCI-E**, **Power On by LAN**, or **PME Event Wake Up** in BIOS/UEFI.
   - **Disable `ErP Ready` / `EuP` / `Deep Sleep` in BIOS** — ErP cuts 5V standby power to the NIC when powered off, which completely breaks WoL.
   - **After a power outage (AC loss)**: Many motherboards will *not* wake via WoL after losing AC power until the machine is powered on once normally and shut down cleanly (`systemctl poweroff`).
   - **Check NIC link LED**: When the server is shut down, the Ethernet port LED on the server/switch should still glow or blink amber/green. If it is completely dark, BIOS or Linux disabled NIC standby power.

5. **Router AP Isolation & VLANs**
   - If your Wi-Fi has **AP / Client Isolation** enabled, or if your Mac is on a different VLAN than the server, UDP broadcasts from Wi-Fi will not reach the wired server.

### Step-by-Step Linux Server Setup

1. **Find your wired Ethernet interface name and MAC address:**
   ```bash
   ip -br link show
   # Example output:
   # enp2s0   UP   aa:bb:cc:dd:ee:ff <BROADCAST,MULTICAST,UP,LOWER_UP>
   ```
   Copy that MAC address (`aa:bb:cc:dd:ee:ff`) into **RackPulse → Edit Server → MAC Address (Wake-on-LAN)**.

2. **Check if your NIC supports WoL and enable it (`g` = MagicPacket):**
   ```bash
   sudo apt install -y ethtool   # Debian/Ubuntu
   sudo ethtool enp2s0 | grep -i wake-on
   # Look for:
   #   Supports Wake-on: pumbg   (must contain 'g')
   #   Wake-on: g                (if it says 'd', WoL is currently disabled!)

   # Enable immediately (until next reboot):
   sudo ethtool -s enp2s0 wol g
   ```

3. **Make `wol g` persistent across reboots** *(Linux resets it to `d` on boot by default!)*:
   - **Option 1 — Netplan *(Recommended on Ubuntu Server)*:**
     > [!IMPORTANT]
     > On Ubuntu Server managed by **Netplan + `systemd-networkd`**, omitting `wakeonlan: true` causes Netplan to **explicitly generate `WakeOnLan=off`** in `/run/systemd/network/10-netplan-<iface>.link` on every boot — which overrides BIOS settings, leaves `ethtool` at `Wake-on: d`, and disables both sysfs `power/wakeup` and ACPI `PXSX` wakeup for the NIC.

     Edit `/etc/netplan/*.yaml` (e.g. `00-installer-config.yaml`) and add `wakeonlan: true` under your wired interface:
     ```yaml
     network:
       version: 2
       ethernets:
         enp2s0:
           match:
             macaddress: "aa:bb:cc:dd:ee:ff"
           dhcp4: true
           set-name: "enp2s0"
           wakeonlan: true
     ```
     Then apply it:
     ```bash
     sudo netplan generate && sudo netplan apply
     sudo ethtool -s enp2s0 wol g   # ensure active immediately
     ```
   - **Option 2 — NetworkManager (`nmcli`):**
     ```bash
     nmcli connection modify "Wired connection 1" 802-3-ethernet.wake-on-lan magic
     ```
   - **Option 3 — `systemd` service *(non-Netplan distros)*:**
     ```bash
     sudo tee /etc/systemd/system/wol@.service >/dev/null <<'EOF'
     [Unit]
     Description=Enable Wake-on-LAN for %i
     After=network.target

     [Service]
     Type=oneshot
     ExecStart=/usr/sbin/ethtool -s %i wol g

     [Install]
     WantedBy=multi-user.target
     EOF

     sudo systemctl daemon-reload
     sudo systemctl enable --now wol@enp2s0
     ```
     *(If your server uses Netplan, still set `wakeonlan: true` in `/etc/netplan/*.yaml` so `10-netplan-<iface>.link` doesn't stay at `WakeOnLan=off`.)*

4. **Verify all WoL layers are enabled before shutting down:**
   ```bash
   # 1. systemd-networkd link file (if using Netplan) -> WakeOnLan=magic
   sudo cat /run/systemd/network/10-netplan-enp2s0.link

   # 2. ethtool -> Wake-on: g
   sudo ethtool enp2s0 | grep -i wake-on

   # 3. sysfs & ACPI wakeup -> enabled / *enabled
   cat /sys/class/net/enp2s0/device/power/wakeup
   grep -E "PXSX|$(basename $(readlink -f /sys/class/net/enp2s0/device))" /proc/acpi/wakeup
   ```

### Troubleshooting WoL
If Wake-on-LAN still does not power on the server:
1. **Check the Linux side first** using the 3 verification commands in Step 4 above. On Ubuntu Server, the most common culprit is `/run/systemd/network/10-netplan-<iface>.link` containing `WakeOnLan=off` because `wakeonlan: true` was missing in `/etc/netplan/*.yaml`.
2. **Verify Magic Packets actually arrive** while the server is still **online**:
   ```bash
   sudo tcpdump -i enp2s0 -n -x udp port 9
   ```
   If you see a 102-byte UDP packet starting with `ffff ffff ffff` followed by your MAC address repeated 16 times, your network and macOS permissions are working — any remaining issue is in BIOS (`ErP` / `Wake on LAN`) or `ethtool`/Netplan persistence.

---

## Installing the App

### macOS (Prebuilt Release or Source)
1. **Prebuilt**: Download `RackPulse-v0.2.0-macOS.dmg` from [GitHub Releases](https://github.com/vbazavliuk/RackPulse/releases), drag **RackPulse** to **Applications**, and open it. *(If macOS Gatekeeper warns about an ad-hoc open-source build, right-click → Open or run `xattr -cr /Applications/RackPulse.app`.)*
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
