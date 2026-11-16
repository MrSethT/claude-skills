---
name: effectcraft
description: Open EffectCraft with its control bridge on port 9877 and connect to it (launch if not running, then verify). Use when the user runs /effectcraft or asks to start, open, or connect to EffectCraft.
---

# Start and connect to EffectCraft

EffectCraft is at `C:\Program Files\EffectCraft\`. The GUI (`effectcraft.exe`) only opens its
control bridge when launched with `--control <port>` (NOT `--bridge`, which the GUI rejects).
The CLI / MCP server (`effectcraft-cli.exe`) attaches with `--bridge 9877`.

## Steps

1. Check whether the bridge is already up (PowerShell):
   ```
   & "C:\Program Files\EffectCraft\effectcraft-cli.exe" info --bridge 9877
   ```
   If it prints `EffectCraft <version> (bridge)`, it's already connected — skip to step 4.

2. If it fails with "cannot connect": an EffectCraft window opened without `--control` can't be
   attached to. If `Get-Process effectcraft` shows one running, ask the user before closing it
   (they may have unsaved work). Then launch:
   ```
   Start-Process "C:\Program Files\EffectCraft\effectcraft.exe" -ArgumentList "--control","9877"
   ```
   To open a project, add its `.ecproj` path as an extra argument if the user named one.

3. Wait ~8 seconds, then re-run the `info --bridge 9877` check from step 1. Retry once more if needed.

4. Connect: use the `effectcraft` MCP tools (`mcp__effectcraft__*`, registered at user scope as
   `effectcraft-cli.exe mcp --bridge 9877`). If those tools are not loaded in this session, load
   them via ToolSearch; if they don't exist at all, drive the app through the CLI with
   `--bridge 9877` on each command (`info`, `commands`, `exec`, `run`, `props`, `get`, `set`,
   `render-frame`, `render`, `script`) — and tell the user that starting a new session will pick up
   the MCP server.

5. Report the version line and the open project in one or two sentences.
