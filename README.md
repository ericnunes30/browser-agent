# BrowserAgent

AI-powered Chrome extension (Manifest V3) — navigate, click, type, and extract data from any webpage via configurable LLM providers.

## Structure

- `extension/` — extension source (side panel, service worker, content scripts, `manifest.json`, `docs/`)
- `mcp-host/` — Go daemon bridging the extension to MCP/Claude (`SPEC.md`)
- `scripts/` — build and diagnostic scripts (`sync-models.js`, `health-check.js`)
- `.docs/` — research, reference docs and internal checklists
- `.specs/` — specs, tasks and execution reviews

## Quick start

```bash
npm install
npm run build        # tsc + vite build -> dist/
npm run sync-models  # sync model catalog
npm run pack         # zip dist/ -> browser-agent.zip
```

Load `dist/` as an unpacked extension in `chrome://extensions` (Developer mode).

```bash
cd mcp-host
go build -o browseragent-bridge.exe ./cmd/daemon
./browseragent-bridge.exe install-skill --client opencode  # or: claude-code | claude-desktop
```

### Auto installer (Windows, no admin)

```powershell
irm https://github.com/ericnunes30/browser-agent/releases/latest/download/install.ps1 | iex
```

Downloads the bridge + extension to `%LOCALAPPDATA%/BrowserAgent/`, writes the MCP client
config (`setup --client opencode`), and opens `chrome://extensions` for the one manual step
(Chrome does not allow silent extension installs): Load unpacked → the `extension` folder,
open the side panel once, click Connect.

## MCP on-demand lifecycle (no resident daemon)

The agent spawns the daemon per session (`command: [.../browseragent-bridge.exe, --port 18765, --stdio]`).
Stdin EOF ends the session and the daemon exits — nothing stays resident. Do not use `daemon start`
unless you explicitly want a persistent background instance.

- The extension only dials out: `ws://127.0.0.1:18765/ws`. The daemon never dials back.
- Reconnect survives SW suspend/reboot via the `ba-mcp-reconnect` alarm (30s). `setTimeout`
  alone dies when the MV3 service worker suspends, so the alarm re-dials when the daemon appears.
- `tools/list` serves the disk cache (`%APPDATA%/BrowserAgent/tools-cache.json`) even before the
  extension connects, and waits up to ~35s for the first dial-in. So a fresh session shows
  `Connected` instead of `Error`; `tools/call` answers `TAB_GONE` until the extension connects.

## Add the MCP to your agent

Automatic (per client, idempotent — safe to re-run):

```bash
browseragent-bridge.exe setup --client opencode         # or: claude-code | claude-desktop
# Windows one-liner:
irm https://github.com/ericnunes30/browser-agent/releases/latest/download/install.ps1 | iex
.\install.ps1 -Client claude-code   # para outro cliente
```

What `setup` writes (same blocks below, so manual editing gives the identical result):

**Opencode** — `%USERPROFILE%/.config/opencode/opencode.json` (Linux/mac: `~/.config/opencode/opencode.json`), under `"mcp"`:

```json
"browser-agent": {
  "type": "local",
  "command": ["C:\\Users\\VOCE\\AppData\\Local\\BrowserAgent\\browseragent-bridge.exe", "--port", "18765", "--stdio"],
  "enabled": true,
  "timeout": 60000
}
```

Restart the opencode terminal after editing so it picks up the new MCP. New session → `/mcps` → `browser-agent Connected`.

**Claude Code** — `%USERPROFILE%/.claude.json`, under `"mcpServers"`:

```json
"browser-agent": {
  "command": "C:\\Users\\VOCE\\AppData\\Local\\BrowserAgent\\browseragent-bridge.exe",
  "args": ["--port", "18765", "--stdio"]
}
```

**Claude Desktop** — `%APPDATA%/Claude/claude_desktop_config.json` (macOS: `~/Library/Application Support/Claude/claude_desktop_config.json`, Linux: `~/.config/Claude/claude_desktop_config.json`), under `"mcpServers"` — same block as Claude Code. Restart Claude Desktop after editing.

Notes:

- Every client spawns the daemon via stdio (on-demand); nothing stays resident. The daemon exits on stdin EOF.
- Keep `--port 18765` in sync with `%APPDATA%/BrowserAgent/config.json` (`{"port": 18765}`).
- The extension must be loaded and its side panel opened at least once so it pairs (token via TOFU) and dials `ws://127.0.0.1:18765/ws`.

## Troubleshooting

| Symptom | Check / fix |
|---|---|
| `/mcps` shows `browser-agent Error` | Reproduce: `printf '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}\n{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}\n` \| `browseragent-bridge.exe --port 18765 --stdio`. `{"tools":[]}` = daemon OK, extension offline. |
| `extension_connected:false` in `GET /status` | Open the side panel once (wakes the SW), click **Connect**. Pairing code is in `/status` (`pairing_code`). |
| Empty tools right after reboot | Normal for ~30s (alarm window). Re-list after the extension connects; the first live list writes the cache. |
| Token out of sync (WS 403) | Self-heals: after 2 failed dials the extension probes `GET /ws` (403=bad token) and re-pairs via TOFU. Fallback: Service Worker console → `await chrome.storage.local.remove(['ba-mcp-token','ba-mcp-port'])`. `daemon --reset-token` only if you want to invalidate everything. |
| Persistent instance stuck on the port | `browseragent-bridge.exe stop` (on-demand needs the port free or client-forward mode). |

## Docs

- Privacy policy: `extension/docs/PRIVACY_POLICY.md`
- MCP bridge: `extension/docs/mcp-bridge.md`
- Web Store checklist: `.docs/CHROME_WEBSTORE_CHECKLIST.md`
- Claude-extension research: `.docs/claude-extension/`
