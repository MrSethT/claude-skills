---
name: vectorcraft
description: Open VectorCraft with its control bridge on port 7979 and connect to it (launch if not running, then verify). Use when the user runs /vectorcraft or asks to start, open, or connect to VectorCraft.
---

# Start and connect to VectorCraft

VectorCraft is at `C:\Program Files\ArtCraft\VectorCraft\` (under `ArtCraft`, unlike EffectCraft and
FilmCraft). The GUI (`vectorcraft.exe`) only opens its control bridge when launched with
`--control <port>`. The CLI / MCP server (`vectorcraft-cli.exe`) attaches with
`mcp --connect 127.0.0.1:7979`. No token is needed. (EffectCraft uses 9877, FilmCraft 9878.)

## Steps

1. Check whether the bridge is already up (PowerShell). `vectorcraft-cli info` takes a file and
   can't probe the bridge, so test the port:
   ```
   $c = New-Object Net.Sockets.TcpClient; try { $c.Connect('127.0.0.1',7979); 'up' } catch { 'down' } finally { $c.Close() }
   ```
   If it prints `up`, skip to step 4.

2. If it prints `down`: a VectorCraft window opened without `--control` can't be attached to. If
   `Get-Process vectorcraft` shows one running, ask the user before closing it (they may have
   unsaved work). Then launch:
   ```
   Start-Process "C:\Program Files\ArtCraft\VectorCraft\vectorcraft.exe" -ArgumentList "--control","7979"
   ```
   To open a document, add its path (`.vectorcraft`, `.svg`, `.ai`, `.pdf`, ...) as an extra
   argument if the user named one.

3. Wait about 3 seconds, then run the step 1 check again. Retry a few times if needed.

4. Connect using the `vectorcraft` MCP tools (`mcp__vectorcraft__*`). If they aren't loaded in this
   session, load them via ToolSearch. The server exits if the bridge is down when the session
   starts, so if it's listed as failed to connect, launching the app isn't enough: tell the user to
   start a new session (or reconnect the server) now that the app is running. If it isn't listed
   at all, check `claude mcp get vectorcraft`; if that finds nothing, it isn't registered. Give
   the user this command to run once in a terminal (or ask them to approve it):
   ```
   claude mcp add --scope user vectorcraft -- "C:\Program Files\ArtCraft\VectorCraft\vectorcraft-cli.exe" mcp --connect 127.0.0.1:7979
   ```
   A new session is needed to pick up the server. The other CLI subcommands don't attach to the
   live window: `run` and `convert` work headlessly on files, so they can cover file-only work
   until then, but tell the user the open window won't change.

5. Using `doc_inspect` (or `inspect_document`), report the open document and its artboards in one
   or two sentences.
