# Psiphon → System-Wide Tunnel (via sing-box)

Turn Psiphon 3's local SOCKS5 proxy into a VPN-like, system-wide tunnel on Windows, while keeping Psiphon's own traffic **outside** the tunnel so it can always reach its servers directly.

## Quick Start

Requires Windows 10/11, [Psiphon 3](https://psiphon.ca/), and `winget` (included with current Windows).

1. **Set up Psiphon.** Open Psiphon 3, go to **Options → Local Proxy Ports**, set the **SOCKS port** to `1081`, then connect.
2. **Get the files.** Clone or download this repo so `config.json` and `start-singbox.bat` are in the same folder.
3. **Run the launcher.** Double-click `start-singbox.bat` and accept the admin (UAC) prompt. If sing-box isn't installed, the script installs it with `winget install sing-box`, then validates the config and starts the tunnel.
4. **Verify.** Open an IP-check site in your browser. It should show Psiphon's exit IP, and `psiphon3.exe` keeps its own direct connection.
5. **Stop.** Close the window or press **Ctrl+C**. Your normal network routes are restored automatically.

> Always start and connect Psiphon **before** running the launcher. If you use a different SOCKS port, update `server_port` in `config.json` to match.

## Purpose

Psiphon 3 exposes a local SOCKS/HTTP proxy, but only apps that support proxies use it. Tools like `tun2proxy` can create a virtual network adapter, but they send *all* traffic through the proxy, including Psiphon's own connections. That creates a routing loop, because Psiphon can't reach its servers through itself.

Psiphon's server IPs change constantly, so an IP-based bypass list doesn't work. This project uses [sing-box](https://github.com/SagerNet/sing-box), which can route **per process**:

- `psiphon3.exe` → goes **direct** (never enters the tunnel)
- Everything else → goes through **Psiphon's local SOCKS5 proxy**

## How it works

```
 Any app ──► TUN adapter (sing-box) ──► Psiphon SOCKS5 (127.0.0.1:1081) ──► Psiphon servers ──► Internet
                                                       ▲
 psiphon3.exe ─────────────── direct (bypasses TUN) ───┘
```

- sing-box creates a TUN adapter and takes over the system routes.
- A routing rule matches `psiphon3.exe` by process name and sends it direct.
- DNS is hijacked and resolved over TCP through the proxy, because Psiphon's SOCKS5 does not carry UDP.
- Private/LAN addresses bypass the tunnel.

## Repository contents

| File | Description |
|------|-------------|
| `config.json` | sing-box configuration |
| `start-singbox.bat` | Elevates to admin, installs sing-box via winget if it's missing, validates the config, and starts sing-box |

## Requirements

- Windows 10/11
- [Psiphon 3 for Windows](https://psiphon.ca/)
- [sing-box](https://github.com/SagerNet/sing-box) 1.14 or newer (the config uses the current DNS server format). The launcher installs it automatically if it's missing.
- `winget` (Windows Package Manager, included with current Windows 10/11) for the automatic install. Without it, install sing-box manually.
- Administrator rights (needed to create the TUN adapter and change routes)

## Installation

### 1. Configure Psiphon

1. Open Psiphon 3 and go to **Options → Local Proxy Ports**.
2. Set a fixed **SOCKS port**, for example `1081`.
3. Make sure Psiphon is in normal proxy mode, not a whole-device mode if your version offers one.
4. Connect, then check Task Manager to confirm the process name is `psiphon3.exe`.

### 2. Install sing-box (automatic)

Nothing to do here. On launch, `start-singbox.bat` looks for sing-box and, if it isn't found, installs it with:

```powershell
winget install sing-box
```

It searches your `PATH` first, then winget's install folders, so no version number is hardcoded and winget upgrades won't break it.

To install it yourself beforehand, either run the command above or download the `windows-amd64` zip from the [sing-box releases page](https://github.com/SagerNet/sing-box/releases) and add the folder to your `PATH`. Verify with:

```powershell
sing-box version
```

If sing-box complains about a missing `wintun.dll`, download it from [wintun.net](https://www.wintun.net/) and place it next to `sing-box.exe`.

### 3. Add the config

Keep `config.json` in the same folder as `start-singbox.bat` (for example, the cloned repo folder), and edit the SOCKS port if you chose something other than `1081`:

```json
{
  "log": { "level": "info" },
  "dns": {
    "servers": [
      { "type": "tcp", "tag": "dns-proxy", "server": "1.1.1.1", "detour": "psiphon" },
      { "type": "local", "tag": "dns-local" }
    ],
    "final": "dns-proxy"
  },
  "inbounds": [
    {
      "type": "tun",
      "tag": "tun-in",
      "address": ["172.19.0.1/30"],
      "auto_route": true,
      "strict_route": true
    }
  ],
  "outbounds": [
    { "type": "socks", "tag": "psiphon", "server": "127.0.0.1", "server_port": 1081, "version": "5" },
    { "type": "direct", "tag": "direct" }
  ],
  "route": {
    "auto_detect_interface": true,
    "default_domain_resolver": "dns-local",
    "rules": [
      { "action": "sniff" },
      { "process_name": ["psiphon3.exe"], "outbound": "direct" },
      { "protocol": "dns", "action": "hijack-dns" },
      { "ip_is_private": true, "outbound": "direct" },
      { "network": "udp", "port": 443, "action": "reject" }
    ],
    "final": "psiphon"
  }
}
```

> **Rule order matters.** The Psiphon rule must stay above `hijack-dns`, otherwise Psiphon's own DNS lookups get routed into the tunnel and it can't connect.

### 4. Launcher

`start-singbox.bat` needs no editing. It uses its own folder, so just keep it next to `config.json`.

## Usage

1. Start Psiphon and wait until it is connected.
2. Run `start-singbox.bat`. It asks for admin rights automatically, and on the first run it installs sing-box if it's missing.
3. Leave the window open. Close it or press **Ctrl+C** to stop and restore your normal routes.

Manual alternative, from an Administrator PowerShell:

```powershell
sing-box check -c config.json
sing-box run -c config.json
```

## Verify it works

1. In the sing-box log, `psiphon3.exe` connections should go to `outbound/direct[direct]` and everything else to `outbound/socks[psiphon]`.
2. Visit an IP-check site in your browser. It should show Psiphon's exit IP.
3. Run `curl https://ifconfig.me` in a terminal to confirm non-browser apps are tunneled too.

## Run at login (optional)

1. Open **Task Scheduler → Create Task**.
2. **General:** tick **Run with highest privileges**.
3. **Triggers:** add **At log on**, with a delay of about 30 seconds so Psiphon is up first.
4. **Actions:** **Start a program** → point it at `start-singbox.bat`.

## Limitations

- **No UDP.** Psiphon's local proxy is SOCKS5 without UDP support. QUIC/HTTP3, most games, and VoIP won't work through the tunnel. The config rejects UDP/443 so browsers fall back to TCP quickly.
- **Windows only** as written. The same approach works on Linux and macOS with different process names and launch steps.
- **Psiphon must be connected first.** If it isn't, tunneled traffic will fail until it connects.
- **The process name must match.** If Psiphon's executable is renamed, update `process_name` in the config.

## Troubleshooting

| Symptom | Likely cause / fix |
|---------|--------------------|
| Psiphon can't connect or reconnect | Process name doesn't match. Check the log to see which outbound `psiphon3.exe` uses. |
| Everything times out | Psiphon isn't connected, or the SOCKS port in `config.json` doesn't match Psiphon's. |
| `config check` fails after an update | sing-box's config format changes between versions. See the [migration guide](https://sing-box.sagernet.org/migration/). |
| "winget is not available" | Install or update *App Installer* from the Microsoft Store, or install sing-box manually and add it to your `PATH`. |
| "Installation finished but sing-box.exe could not be located" | Close the window and run the script again so it picks up the refreshed `PATH`. |
| "config.json not found" | Put `config.json` in the same folder as `start-singbox.bat`. |
| Missing `wintun.dll` | Download it from wintun.net and put it next to `sing-box.exe`. |
| Can't reach local network devices | Check that `ip_is_private` rule is present and that the TUN address range doesn't overlap your LAN. |

## Disclaimer

This project is not affiliated with Psiphon or the sing-box project. It's a configuration and launcher script only. Make sure your use of Psiphon complies with its terms and the laws where you live. Routing all system traffic through any proxy means that proxy can see your unencrypted traffic, so prefer HTTPS and avoid sensitive logins on untrusted networks.

## Credits

- [sing-box](https://github.com/SagerNet/sing-box) by SagerNet
- [Psiphon](https://psiphon.ca/)
- [Wintun](https://www.wintun.net/) by WireGuard

## License

Choose a license for the repo (MIT is a common choice for config/scripts) and add a `LICENSE` file.
