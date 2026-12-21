<p align="center">
  <img src="assets/icon.png" width="112" alt="RackPulse icon" />
</p>

<h1 align="center">RackPulse</h1>

<p align="center">
  Open-source, privacy-first server monitoring widgets and macOS Menu Bar app for <strong>iOS, iPadOS, and macOS</strong> — with Small, Medium, and Large widgets, multi-widget presets, live Swift Charts, safe Reboot / Shutdown controls, and an ultra-lightweight Go agent.
</p>

---

## Highlights

- **All 3 Widget Sizes + Multi-Widget Presets**:
  - Create multiple **Widget Presets** (e.g. *Main* with CPU/RAM/Disk and *Network* with Network + Ping) and assign a different preset & server to every widget on your Desktop or Home Screen.
  - **4 Visual Styles**: **Numbers**, **Progress Bars**, **Circular Rings**, and **Mini Sparklines** — any subset of metrics (even Network-only!) works in Small, Medium, and Large.
  - **Adaptive Buttons**: Choose which buttons appear (**Refresh**, **Ping / Internet Test**, **Reboot**, **Shutdown**) and toggle **Compact Corner Buttons** so metrics and sparklines expand automatically.
- **Interactive Dashboard & Live History (`Swift Charts`)**:
  - Tap any widget to jump directly to that server's live dashboard with interactive scrubbable charts (**CPU, RAM, CPU Temperature, Network RX/TX**) across `15m / 1h / 6h / 24h`.
  - **Multi-Disk & S.M.A.R.T. Health**: Aggregate usage across all mounted disks or pin any specific mount point (`/`, `/mnt/data`) to your widgets.
- **macOS Native Experience**:
  - **Dual-Click Menu Bar Widget**: Left-click opens a live mini-widget popover; right-click opens quick actions (Open, Settings, Refresh, Launch at Login, Quit). Can be disabled in Settings if you only want Desktop widgets.
  - **Hidden from Dock when closed** (`LSUIElement` + dynamic activation policy) and native **Launch at Login** (`SMAppService`).
  - **Split-View Settings Studio** with a sticky live Small/Medium/Large widget preview.
- **4 Built-in Languages**: `English`, `Русский`, `Українська`, `Deutsch`.
- **Safe Power Controls (Per-Server Policy)**:
  - **2-Step In-Widget (`Arm → Confirm`, 8s TTL)**, **Face ID / Touch ID** in-app confirmation, or **Read-Only** mode.
- **Hybrid Backends & Easy Onboarding**:
  - **`rackpulse-agent`** (Go/Docker/systemd, ~10 MB RAM, 24h RAM history buffer, `/v1/nettest` internet ping check, terminal QR pairing `rackpulse-agent pair`).
  - **SSH (Agentless)**, **Glances**, **Beszel**, and **Netdata** adapters.
  - Add servers via **Manual Setup** (with Ed25519 keygen), **QR Code / URI**, **LAN Bonjour/mDNS**, or **Tailscale API**.
- **No \$99/year Apple Developer Account Required**:
  - **macOS**: Build and run locally forever for free.
  - **iPhone (Forever, Zero Expiry)**: Use the included [`ios-scriptable/`](ios-scriptable/) widget with the free **Scriptable** App Store app + Apple Shortcuts, or sideload the native `.ipa` via **SideStore**.

## Repository Layout

```text
RackPulse/
├── Packages/RackPulseCore/   # Shared Swift 6 package (models, presets, i18n, storage, providers, discovery)
├── App/                      # Universal SwiftUI app (iOS 17+ / macOS 14+, Swift Charts, Menu Bar, Settings Studio)
├── Widget/                   # WidgetKit extension (Small, Medium, Large + AppIntents + Presets)
├── agent/                    # Lightweight Go server agent (metrics, 24h history, nettest, power, Docker & systemd)
├── ios-scriptable/           # Zero-expiry App Store Scriptable widget + Apple Shortcuts guide
├── assets/icon.png           # App icon
├── project.yml               # XcodeGen specification
└── Makefile                  # Build & test automation
```

## Quick Start

### 1. Run `rackpulse-agent` on Your Linux Server
```bash
cd agent
docker compose up -d
# Print a pairing QR code & URI right in your terminal:
docker compose exec rackpulse-agent rackpulse-agent pair
```
*(For Reboot/Shutdown support on bare-metal Linux, install the binary with `agent/rackpulse-agent.service` and `RACKPULSE_ALLOW_POWER=true`.)*

### 2. Build & Run on macOS (Free, No Apple Developer Subscription)
```bash
brew install xcodegen
make xcodegen
xcodebuild -project RackPulse.xcodeproj -scheme RackPulse -destination "platform=macOS" CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO build
```

### 3. Zero-Expiry iPhone Widget (Scriptable)
See [`ios-scriptable/README.md`](ios-scriptable/README.md) for the 2-minute setup with **Scriptable** and **Apple Shortcuts**.

## License

MIT — see [LICENSE](LICENSE).
