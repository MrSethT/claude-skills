---
name: photocraft
description: Open PhotoCraft with its control bridge on port 47611 and connect to it (launch if not running, then verify). Use when the user runs /photocraft or asks to start, open, or connect to PhotoCraft.
---

# Start and connect to PhotoCraft

PhotoCraft is at `C:\Program Files\PhotoCraft\` (not under `ArtCraft`). The GUI (`photocraft.exe`)
only opens its control bridge when launched with `--control <port>`. The MCP server
(`photocraft-cli.exe mcp --bridge 127.0.0.1:47611`) is registered at user scope and reads the shared
token from `%APPDATA%\Photocraft\control.token` via `--control-token-file`. Pass the same file to the
app, and never print the token in chat. (EffectCraft uses 9877, FilmCraft 9878, VectorCraft 7979.)

In bridge mode the **app** decides which files automation may touch. The CLI refuses root flags.
Without `--automation-read-root` / `--automation-write-root` at launch, `doc_open`, `doc_save`,
`doc_place` and the export tools are denied. Read roots can repeat. There is only one write root.

## Steps

1. Check whether the bridge is already up (PowerShell):
   ```
   $c = New-Object Net.Sockets.TcpClient; try { $c.Connect('127.0.0.1',47611); 'up' } catch { 'down' } finally { $c.Close() }
   ```
   If it prints `up`, skip to step 4.

2. If it prints `down`, note that a PhotoCraft window opened without `--control` can't be attached to,
   and a plain launch only opens a tab in that window. If `Get-Process photocraft` shows one
   running, ask the user before closing it (they may have unsaved work). Then launch:
   ```
   $exe = "C:\Program Files\PhotoCraft\photocraft.exe"
   Start-Process $exe -ArgumentList @(
     "--control","47611",
     "--control-token-file","`"$env:APPDATA\Photocraft\control.token`"",
     "--automation-read-root","`"$env:USERPROFILE`"",
     "--automation-read-root","`"G:\My Drive`"",
     "--automation-write-root","`"G:\My Drive\GSBC`""
   )
   ```
   The default write root is `G:\My Drive\GSBC`. If the user wants output somewhere else (for
   example Downloads), use that folder as the write root instead. To open an image, add its path
   (`.pcraft`, `.psd`, `.png`, `.jpg`, ...) as the last argument if the user named one.

3. Wait about 5 seconds, then run the step 1 check again. Retry a few times if needed.

4. Connect using the `photocraft` MCP tools (`mcp__photocraft__*`). If they aren't loaded in this
   session, load them via ToolSearch. If the server shows as failed to connect, check that the app is
   running and tell the user to reconnect the server or start a new session. If it isn't listed,
   check `claude mcp get photocraft`. If that finds nothing, it isn't registered. Give the user this
   command to run once in a terminal (or ask them to approve it):
   ```
   claude mcp add --scope user photocraft -- "C:\Program Files\PhotoCraft\photocraft-cli.exe" mcp --bridge 127.0.0.1:47611 --control-token-file "C:\Users\mrset\AppData\Roaming\Photocraft\control.token"
   ```
   Until then, `photocraft-cli.exe` `run`, `convert`, `info` and `batch` work headlessly on files.
   Tell the user that these don't change the open window.

5. Call `session_list` / `doc_inspect` and report the open documents (name, size, layer count) in
   one or two sentences, or say that no document is open.

## Using it

- Discover commands with `command_list`. Edit with `command_run` / `command_batch` (one history step
  each). Check results with `render_preview` or `ui_screenshot`.
- `doc_save` writes `.pcraft` or exports by extension. The path must be inside the write root.
  Absolute paths with forward slashes work (e.g. `G:/My Drive/GSBC/foo.png`).
- `doc_close` is headless-only. In bridge mode, close with
  `command_run file.close {"document": <index>, "save": "discard"}`. Ask the user first if the
  document has unsaved changes.
- `doc_select` is also headless-only. In bridge mode the newest opened/created document is active.
  Commands such as `image.crop` act on the active document. To switch, use
  `command_run document.activate {"document": <tab index>}` (zero-based, in opening order).
- `doc_place` is disabled in bridge mode. To combine images, `doc_open` each one, `doc_new` the
  target canvas, then `layer.copyToDocument {"document": <target>, "source": <src>, "offset": [dx,dy]}`.
- Removing marks: `select.lasso {"points": [...], "polygonal": true}` (or `select.rect`, with
  `feather` for soft edges), then `edit.contentAwareFill {"layer": id, ...}`. If the fill window
  reaches empty or transparent canvas, it leaves a blank patch. In that case, pass
  `"sampling": "custom", "area": [x,y,w,h]` over clean, similar paper, and use
  `"colorAdaptation": "veryHigh"`. Check by zooming in on the saved file (System.Drawing crop at 3x
  into the scratchpad, then Read).
- `session_list` returns the whole app state (very long). Prefer `doc_inspect` for the active doc.
- Photos on scanned pages: `command_run file.automate.cropAndStraightenPhotos {}` makes a new
  document per photo and returns its box. Rotate sideways plates with
  `image.imageRotation.90cw` / `90ccw`. Check every result by reading the saved file. With a faded
  (vignetted) edge it can stop short, so fall back to `image.crop {x,y,width,height}`.
- If `session_list` reports the scratch disk is low on space, PhotoCraft keeps tiles in memory.
  Mention this before you do heavy work on large images.
