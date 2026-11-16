---
name: pdfcraft
description: Open PdfCraft with its UI control channel (control file %USERPROFILE%\.pdfcraft-control.json) and connect to it (launch if not running, then verify), or do headless PDF work through pdfcraft-cli. Use when the user runs /pdfcraft or asks to start, open, or connect to PdfCraft, or to drive the PdfCraft window.
---

# Start and connect to PdfCraft

PdfCraft is at `C:\Program Files\PdfCraft\`. Unlike EffectCraft / FilmCraft / VectorCraft, its
bridge is not a fixed port: the GUI (`pdfcraft.exe`) opens its UI control channel only when
launched with `--control <file>`, and writes the port and connection details into that file each
launch. The CLI drives it with `pdfcraft-cli ui --control <file> <method> [key=value …]`.
Always use this control file (a folder only the user can write):

```
$ctl = "$env:USERPROFILE\.pdfcraft-control.json"
$cli = "C:\Program Files\PdfCraft\pdfcraft-cli.exe"
```

The control file stays behind after the app exits, so its existence proves nothing — test with a
call.

## Steps

1. Check whether the channel is already up (PowerShell, with `$ctl` / `$cli` set as above):
   ```
   & $cli ui --control $ctl state
   ```
   If it prints state JSON, it's connected — skip to step 4. "can't reach the app on port …" or
   "cannot find the file" means it's down.

2. If it's down: a PdfCraft window opened without `--control` can't be attached to. If
   `Get-CimInstance Win32_Process -Filter "name='pdfcraft.exe'"` shows one, note the file in its
   CommandLine (to reopen it), and ask the user before closing it (they may have unsaved work).
   Then launch:
   ```
   Start-Process "C:\Program Files\PdfCraft\pdfcraft.exe" -ArgumentList "--control",$ctl
   ```
   Add PDF paths as extra arguments (quote paths with spaces) if the user named any, or the file
   the closed window had open. View options also go here: `--page N`, `--zoom 150`,
   `--layout continuous`, `--theme dark`. Don't use `--new-window` unless the user wants a second
   window; without it, files passed to an already-running PdfCraft go to that window instead.

3. Wait about 8 seconds, then run the step 1 check again. Retry once more if needed.

4. Drive the window with `& $cli ui --control $ctl <method> key=value …`. Methods:
   - `state` — open documents (`doc`, `name`, `path`, `pages`, `dirty`), the active view (page,
     zoom, selection), any open dialog, panels, theme.
   - `commands` — every app command with `id`, `label`, `menu`, `shortcut`, `enabled`;
     `command id=<id>` runs one (e.g. `id=file.open`).
   - `open path=<file>` — open a PDF (returns `pending: true`; poll `state` until it appears).
   - `screenshot --out <file.png>` — capture the window (look at it with Read). Keep it in the
     scratchpad directory.
   - `inspect` — the widget tree (`id`, `role`, `clickable`…); then `click`, `focus`, `type`,
     `key`, `set`, `move`, `drag` act on widgets.
   - `resize`, `quit` — window size; close the app (only when the user asks, and never with a
     `dirty` document unless they say so).
   A missing parameter is reported by name (e.g. `ui.open: missing string parameter path`), and an
   unknown method lists all valid ones.

5. Report the PdfCraft version (`& $cli --version`, first line) and the open documents in one or
   two sentences.

## Headless PDF work (no window needed)

For edits to files rather than to the live window, use the CLI directly — it doesn't touch the
open window, so say so if the user expects to see the change there (re-`open` the output after):
- Quick commands: `info`, `render --page N --out x.png`, `text`, `edit` (rotate/delete/move/
  insert-blank/title/author), `combine`, `extract --pages`, `split`, `check`, `audit`
  (faux redactions), `batch --steps convert,ocr,optimize`. `& $cli --help` lists flags.
- The full automation toolset (forms, bookmarks, redaction, stamps, page numbers, links,
  content editing, printing…): `& $cli tools` prints each tool's JSON Schema; run one with
  `& $cli run <tool> key=value …` or several with `& $cli run --script steps.json --report`
  (`[{"tool": "doc_open", "args": {…}}, …]`).
- Write outputs to a new file, never over the user's original, unless they ask.

## MCP server (optional)

`pdfcraft-cli mcp` is a headless MCP server with the same automation tools; it does NOT attach to
the GUI window. If `mcp__pdfcraft__*` tools are loaded (check via ToolSearch), prefer them for
headless work. If the user wants it registered, give them this to run once in a terminal (a new
session picks it up):
```
claude mcp add --scope user pdfcraft -- "C:\Program Files\PdfCraft\pdfcraft-cli.exe" mcp --compact --automation-read-root "C:\Users\mrset" --automation-write-root "C:\Users\mrset"
```
