# RackPulse for iPhone — Zero-Expiry Scriptable Widget

Use this companion module to run **RackPulse** on your iPhone **forever, for free, directly from the App Store** — with **no \$99/year Apple Developer account** and **no 7-day sideloading expiry**.

## Features
- **All 3 Sizes**: Small (1 server), Medium (Single + Reboot/Shutdown/Refresh OR Multi 2–3 servers), Large (Detailed Single + controls OR Multi 4–6 servers).
- **Backends**: `rackpulse-agent`, Glances, Beszel, Netdata.
- **Safe Power Controls**: Reboot & Shutdown buttons trigger an Apple Shortcut with a native confirmation dialog (and optional Face ID).

## 2-Minute Setup

1. Install the free **[Scriptable](https://apps.apple.com/app/scriptable/id1405459188)** app from the iOS App Store.
2. Create a new script named **`RackPulseWidget`** and paste the contents of [`RackPulseWidget.js`](RackPulseWidget.js).
3. Run the script once — it creates `rackpulse-servers.json` in Scriptable's Documents folder.
4. Edit `rackpulse-servers.json` (using Files app → On My iPhone / iCloud Drive → Scriptable) with your server IP/Tailscale address and `RACKPULSE_TOKEN` (see [`servers.example.json`](servers.example.json)).
5. Add a **Scriptable** widget (Small, Medium, or Large) to your Home Screen:
   - **Script**: `RackPulseWidget`
   - **Parameter**:
     - Leave empty (or type a server name like `Homelab`) for **Single-Server** view.
     - Type `multi` for **Multi-Server** view (Medium / Large).

## Optional: Reboot & Shutdown via Apple Shortcuts

Create a Shortcut in Apple **Shortcuts** named **`RackPulse Power`**:
1. **Split Text**: Split `Shortcut Input` by Custom `|` → produces `[action, serverName]`.
2. **Show Alert**: `"Confirm ${action} on ${serverName}?"` (with Cancel button enabled).
3. **Get Contents of URL**:
   - URL: `http://<YOUR_SERVER_IP>:7311/v1/power/${action}`
   - Method: `POST`
   - Header: `Authorization: Bearer <YOUR_RACKPULSE_TOKEN>`
   *(Or use Shortcuts' built-in **Run Script Over SSH** action if you prefer agentless SSH power commands!)*

> **Tip (Wake-on-LAN):** If you power off your server and want to wake it via WoL from RackPulse (on the same LAN), make sure BIOS WoL is enabled **and** `wakeonlan: true` is set in Netplan (Ubuntu Server) / `Wake-on: g` in `ethtool` — see the full [Wake-on-LAN setup & troubleshooting guide](../README.md#wake-on-lan-wol-how-it-works-setup--caveats).
