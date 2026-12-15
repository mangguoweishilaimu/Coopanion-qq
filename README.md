# Coopanion × QQ Bridge

[English](README.md) | [简体中文](README.zh-CN.md)

A small Windows watchdog that keeps **QQ connected to Coopanion's desktop pet** —
automatically, and only while Coopanion is actually running.

It was built to solve one concrete problem: Coopanion's QQ world needs an
[OneBot v11](https://github.com/botuniverse/onebot-11) endpoint (a forward
WebSocket, default `ws://127.0.0.1:3001`) that only exists after the SnowLuma
protocol runtime is running and has injected itself into a logged-in QQNT
client. Doing that by hand after every boot is tedious, and starting the bridge
at boot wastes resources when Coopanion is closed.

## How it works

A scheduled task runs `bridge-check.vbs` once at logon and every minute
afterwards. `bridge-check.vbs` launches `bridge-check.ps1` **without a console
window**. The script checks, in order:

| Situation | Action |
|---|---|
| Coopanion is not running | Do nothing. If Coopanion has been gone for `idleMinutes` (default 2), stop SnowLuma and clean up its state. |
| Coopanion is running, SnowLuma is not | Start SnowLuma hidden (`run-hidden.vbs`). |
| SnowLuma is up, no QQ account online | Find the logged-in `QQ.exe` process and inject it through SnowLuma's WebUI API. |
| Everything is up | Exit quietly. |

```
Task Scheduler (every 1 min)
  └─ wscript.exe bridge-check.vbs        (GUI subsystem: no console flash)
       └─ powershell.exe -File bridge-check.ps1   (window style 0)
            ├─ Coopanion not running?  ── yes ─▶ idle-reclaim SnowLuma after 2 min
            ├─ SnowLuma running?       ── no  ─▶ wscript run-hidden.vbs
            └─ POST /api/login ─▶ GET /api/qq-list ─▶ POST /api/processes/{pid}/load
```

Everything is idempotent: each tick only acts on what is actually missing.

## Requirements

- Windows 10 / 11
- Windows PowerShell 5.1 (built in)
- [Coopanion](https://github.com/Pal-AI-Lab/Coopanion) desktop pet
- QQNT client, logged in
- [SnowLuma](https://github.com/SnowLuma/SnowLuma) runtime extracted into the
  same folder (its `node.exe`, `index.mjs`, `client/`, `native/`, and the
  launcher files). These are third-party binaries and are **not committed**
  (see `.gitignore`).

## Files

| File | Purpose |
|---|---|
| `bridge-check.ps1` | Main watchdog logic. |
| `bridge-check.vbs` | Windowless launcher for the watchdog (called by the task). |
| `run-hidden.vbs` / `run-snowluma.cmd` | Windowless start of SnowLuma with the required environment variables. |
| `secrets.json` | **Your** password/config (git-ignored). See `secrets.example.json`. |
| `secrets.example.json` | Template with every optional setting and its default. |
| `bridge-task.example.xml` | Scheduled-task template. Edit the two placeholders, import it. |
| `bridge.log` | Runtime log (git-ignored). |

## Setup

1. Extract SnowLuma into this folder so that `node.exe`, `index.mjs`,
   `run-snowluma.cmd` and `run-hidden.vbs` sit next to `bridge-check.ps1`.
2. Open SnowLuma's WebUI (`http://127.0.0.1:5099`) once, log in with the
   initial password printed in its console, and change it. Put that password
   into `secrets.json`:

   ```json
   {
     "snowLumaPassword": "your-new-password"
   }
   ```

   In the same WebUI, open the account's OneBot settings and **disable the
   `#sl` status command** (`statusCommand.enabled = false`). Otherwise QQ
   members can trigger status replies that bypass Coopanion's draft-confirm gate.
   Also copy the account's OneBot WS `accessToken` — Coopanion's QQ "gate"
   panel needs the same token.
3. In Coopanion's WebUI → QQ → 接入门, set:
   - WS URL: `ws://127.0.0.1:3001`
   - Access token: the token from step 2
4. Import the scheduled task: edit `<DOMAIN\USER>` and the two paths in
   `bridge-task.example.xml`, then:

   ```cmd
   schtasks /create /tn "DSH-QQ-Bridge" /xml bridge-task.example.xml /f
   ```

5. Start Coopanion (with QQ logged in). Within a minute the script starts
   SnowLuma and injects QQ; watch the result in `bridge.log`.

### SnowLuma integrity note

If SnowLuma starts as a *low-integrity* process it cannot see the QQ client.
This happens when files were downloaded through a restricted browser/sandbox.
Fix the files' integrity label once:

```powershell
icacls "C:\path\to\SnowLuma" /setintegritylevel "(OI)(CI)Medium" /T
```

## Configuration (`secrets.json`)

All settings are optional except the password; defaults are shown in
`secrets.example.json`.

| Key | Default | Meaning |
|---|---|---|
| `snowLumaPassword` | — (required) | Password for the SnowLuma WebUI login API. |
| `snowLumaUrl` | `http://127.0.0.1:5099` | SnowLuma WebUI base URL. |
| `triggerProcess` | `Coopanion` | Process name whose presence turns the bridge on. |
| `snowLumaCommandLineHint` | `*SnowLuma*index.mjs*` | Wildcard matched against `node.exe` command lines to find SnowLuma. |
| `startScript` | `run-hidden.vbs` | Launcher used to start SnowLuma. |
| `idleMinutes` | `2` | Minutes after Coopanion closes before SnowLuma is stopped. |
| `startTimeoutSeconds` | `60` | How long to wait for SnowLuma to appear. |
| `loginTimeoutSeconds` | `60` | How long to wait for the WebUI login. |

## Design notes (real bugs hit while building this)

- **Console window flashing.** Scheduling `powershell.exe` directly with
  `-WindowStyle Hidden` still creates a console window briefly (it is hidden
  after creation). The task therefore starts `wscript.exe`, a GUI-subsystem
  program, which runs PowerShell with window style `0`.
- **Scheduled-task repetition needs a past start boundary.** A `TimeTrigger`
  with a future `StartBoundary` does not begin repeating until that time.
  `StartBoundary` is set to `2020-01-01` so the one-minute repetition is live
  immediately.
- **PowerShell 5.1 encoding.** PS 5.1 reads BOM-less scripts as the system ANSI
  code page. Non-ASCII comments can swallow the following line. The scripts here
  are kept ASCII-only (or UTF-8 with BOM).
- **`PSScriptRoot` vs working directory.** The script resolves all paths from
  its own folder, because Task Scheduler's working directory is not guaranteed.
- **VBS quoting.** Passing a quoted path through `cmd /c` requires exactly one
  layer of quoting; a doubled `""""path""""` breaks path resolution.
- **Wildcard leading `*`.** `node.exe`'s command line starts with a quoted
  executable path, so matching requires `*SnowLuma*index.mjs*`, not
  `SnowLuma*index.mjs*`.
- **Wildcard matching is idempotent per tick** and `MultipleInstancesPolicy` is
  set to `IgnoreNew` so overlapping runs cannot double-start SnowLuma.

## Security

- `secrets.json`, all logs and the vendored SnowLuma runtime are git-ignored.
- The committed scripts contain no passwords, tokens, QQ numbers or paths
  specific to the author's machine.
- SnowLuma is a third-party project with its own license (source-available,
  non-commercial); it is not redistributed here.
