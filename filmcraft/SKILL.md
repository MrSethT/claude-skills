---
name: filmcraft
description: Open FilmCraft with its control bridge on port 9878 and connect to it (launch if not running, then verify). Use when the user runs /filmcraft or asks to start, open, or connect to FilmCraft.
---

# Start and connect to FilmCraft

FilmCraft is at `C:\Program Files\ArtCraft\FilmCraft\`. The GUI (`filmcraft.exe`) only opens its control
bridge when launched with `--control <port>` AND the env var `FILMCRAFT_CONTROL_TOKEN` (64 hex
chars) is set. The CLI / MCP server (`filmcraft-cli.exe`) attaches with `--bridge 127.0.0.1:9878`
and must see the same token in its environment. (EffectCraft uses 9877, so FilmCraft uses 9878.)

The shared token lives in `%APPDATA%\FilmCraft\control.token`. Never print it in chat.

## Steps

1. Load the token and check whether the bridge is already up (PowerShell):
   ```
   $env:FILMCRAFT_CONTROL_TOKEN = (Get-Content "$env:APPDATA\FilmCraft\control.token" -Raw).Trim()
   & "C:\Program Files\ArtCraft\FilmCraft\filmcraft-cli.exe" --bridge 127.0.0.1:9878 --compact inspect project
   ```
   If it prints project JSON, the bridge is already up. Skip to step 4.
   If the token file is missing, create one with 32 random bytes as hex (no newline), and tell the
   user the MCP registration in step 4 must be redone with the new token.

2. If it can't connect: a FilmCraft window opened without `--control` can't be attached to. If
   `Get-Process filmcraft` shows one running, ask the user before closing it (they may have unsaved
   work). Then launch it, in the same PowerShell call that sets the env var so the app inherits it:
   ```
   $env:FILMCRAFT_CONTROL_TOKEN = (Get-Content "$env:APPDATA\FilmCraft\control.token" -Raw).Trim()
   Start-Process "C:\Program Files\ArtCraft\FilmCraft\filmcraft.exe" -ArgumentList "--control","9878"
   ```
   If the user named a project, add its `.fcproj` path as an extra argument.

3. Wait about 8 seconds, then run the step 1 check again. Retry once more if needed.

4. Connect using the `filmcraft` MCP tools (`mcp__filmcraft__*`). If they aren't loaded in this
   session, load them via ToolSearch. If they don't exist at all, the server isn't registered. Give
   the user this command to run once in a terminal, where `<token>` is the contents of the token
   file (or ask them to approve it):
   ```
   claude mcp add --scope user filmcraft -e FILMCRAFT_CONTROL_TOKEN=<token> -- "C:\Program Files\ArtCraft\FilmCraft\filmcraft-cli.exe" mcp --bridge 127.0.0.1:9878
   ```
   Until the next session picks up the server, drive the app through the CLI with
   `--bridge 127.0.0.1:9878` on each command (`commands`, `describe`, `exec`, `run`, `inspect`,
   `import`, `export`, `render`), with the token env var set in the same PowerShell call.

5. In one or two sentences, report the open project name and the active sequence.
