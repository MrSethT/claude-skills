---
name: solidcraft
description: Open SolidCraft with its control bridge on port 7878, connect to it through the solidcraft-live MCP server (launch if not running, then verify), and load SolidCraft's built-in MCP guides before the first modeling command. Use when the user runs /solidcraft or asks to start, open, or connect to SolidCraft.
---

# Start, connect to and learn SolidCraft

SolidCraft (3D CAD) is at `C:\Program Files\SolidCraft\`. The GUI (`solidcraft.exe`) only opens its
control bridge when launched with `--control <port>`. The CLI / MCP server (`solidcraft-cli.exe`)
attaches to it with `mcp --connect 127.0.0.1:7878`; on this computer it reads the bridge token from
the app's token file by itself (no `--token` needed).

Two MCP servers are registered at user scope:
- `solidcraft-live` = `solidcraft-cli.exe mcp --connect 127.0.0.1:7878` → drives the open app. **Use this one.**
- `solidcraft` = `solidcraft-cli.exe mcp` → headless, its own invisible design. Only for work the user
  doesn't need to see in the window.

## Steps

1. Check whether the bridge is already up (PowerShell):
   ```
   Get-NetTCPConnection -State Listen -LocalPort 7878 -ErrorAction SilentlyContinue |
     ForEach-Object { (Get-Process -Id $_.OwningProcess).ProcessName }
   ```
   If it prints `solidcraft`, the bridge is up — skip to step 4.

2. If nothing is listening: a SolidCraft window opened without `--control` can't be attached to.
   If `Get-Process solidcraft` shows one running, ask the user before closing it (they may have
   unsaved work). Then launch:
   ```
   Start-Process "C:\Program Files\SolidCraft\solidcraft.exe" -ArgumentList "--control","7878"
   ```
   To open a design, add its `.sc` (or `.step`) path as an extra argument if the user named one.

3. Wait ~10 seconds (the app is large), then re-run the step 1 check. Retry once more if needed.

4. Connect: use the `solidcraft-live` MCP tools (`mcp__solidcraft-live__*`). If they aren't loaded in
   this session, load them via ToolSearch (`+solidcraft-live`). If the server isn't registered at all,
   register it and tell the user a new session will pick it up:
   ```
   claude mcp add -s user solidcraft-live -- "C:\Program Files\SolidCraft\solidcraft-cli.exe" mcp --connect 127.0.0.1:7878
   ```
   Until then, `solidcraft-cli.exe` works headless on files only (`exec`, `run`, `eval`, `snapshot`) —
   it can't touch the open window.
   Confirm the server's instructions end with `Backend: connected to the SolidCraft app` (not
   `Backend: headless`).

5. Learn the MCP before the first modeling command (don't explore the command catalog by hand):
   - Call `skill_reference {"skill":"solidcraft-modeling"}` and read it and its `reference.md`
     (command shapes, plane axes, sketch ids, traps). With no MCP session:
     `solidcraft-cli skill solidcraft-modeling` and `solidcraft-cli skill solidcraft-modeling reference.md`.
   - Also load the guide that fits the task when there is one: `solidcraft-editing` (changing an
     existing design), `solidcraft-checking` (build/check/fix loop, porting), `solidcraft-sheetmetal`,
     `solidcraft-mechanisms` (assemblies, joints, motion), `solidcraft-reporting` (bug reports).
     `solidcraft-cli skill` lists them all.
   - Run `inspect_design {"measure":false,"sketches":false}` to see what's open. If it has timeline
     features, ask before `new_design` or `open` — both discard unsaved work.
   - Core tools: `find_commands` / `call_command` reach every command; `batch` builds in stages
     (all-or-nothing, read `failed.index` / `failed.error` on failure); `measure`, `body_topology`,
     `screenshot` to check. The user's current selection arrives at the end of each reply as
     `[Selected in SolidCraft right now: ...]` — use it for "this" / "the selected".

   - **Saving / exporting:** the MCP server may only write inside its own temp folder
     (`%LOCALAPPDATA%\Temp\solidcraft-mcp-<pid>-<id>`, named in the refusal) and the recovery folder.
     Save/export there (create any subfolder with PowerShell first — export won't), then copy the files
     to the user's folder. For 3D printing: `body.print_face` on every body, check `body.print_faces`
     → `all_set`, then `file.export {path, bodies, lay_on_print_faces: true, quality: "fine"}` per part.

6. Report in one or two sentences: bridge up on 7878, the open design (or empty), and which guides
   were loaded.
