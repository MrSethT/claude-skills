---
name: pdf-reduce
description: Shrink a PDF to under 3 MB with PdfCraft, writing a "(reduced)" copy next to the original. Takes an optional file path; with none, uses the newest PDF in Downloads. Use when the user runs /pdf-reduce or asks to reduce, compress, or shrink a PDF (or make it small enough to email/upload).
argument-hint: "[path to PDF]"
---

# Reduce a PDF to under 3 MB

Everything is done by `reduce.ps1` in this skill's folder. It runs PdfCraft headless
(`pdfcraft-cli`), never modifies the original, and prints one JSON result.

## Steps

1. Pick the file:
   - If the arguments name a file, use it. Resolve a bare name against Downloads first, then the
     working directory; if it still doesn't exist, ask the user.
   - If no file is given, pass no `-Path`: the script uses the newest `*.pdf` in
     `%USERPROFILE%\Downloads`, skipping `… (reduced).pdf` copies it made earlier.
   - If the user gives a different limit ("under 2 MB"), pass `-MaxBytes` (MB = 1,000,000 bytes).
   - Image resolution floor: `-MinPpi`, default 200. Pass a different value only if the user asks
     ("keep images at least 250 dpi").

2. Run it (PowerShell, timeout up to 10 minutes; quote the path):
   ```
   & "$env:USERPROFILE\.claude\skills\pdf-reduce\reduce.ps1" -Path "<file.pdf>"
   ```
   It tries the gentlest settings first and stops at the first copy strictly under the limit:
   1. Quality ladder at or above the floor: `ppi-300-q85`, `ppi-250-q80`, `ppi-200-q75` (images
      downsampled to that ppi, JPEG quality q; steps below `-MinPpi` are skipped).
   2. Below the floor, only if nothing above fits: `below-floor-ppi-150-q65`, then
      `optimize-target` (PdfCraft's `target_bytes` ladder, 110…36 ppi / JPEG 45…12), then
      `optimize-aggressive` (also strips metadata, attachments, tags, thumbnails).
   3. `flatten+…` — for vector-heavy pages (Canva exports) with no images to shrink: renders each
      page to a 300 dpi JPEG, rebuilds the PDF at the same page size, runs OCR so the text stays
      searchable, then runs the same ladder (300/85 first) on that.

   Output: `<name> (reduced).pdf` beside the original (`(reduced 2)`, … if taken). Nothing is
   overwritten.

3. Read the JSON and report in a sentence or two: input file, size before → after (in MB), the
   output path, and the step used (`used_pass`, e.g. "300 ppi, JPEG 85").
   - `below_min_ppi: true` → say images had to go below the floor (`min_ppi`) to fit.
   - `under_limit: true` with `note: already under the limit` → say so; nothing was written.
   - `flattened: true` → mention that the pages are now images: they look the same and the text
     is searchable via OCR, but links don't work and text can't be edited. If a pass `note` says
     OCR failed, say the text isn't searchable.
   - `under_limit: false` → do NOT say it worked. Report the smallest size reached (that copy
     was still written to `output`) and offer options: split the file
     (`pdfcraft-cli split <file> --every N`), or flatten at a lower resolution.
   - A thrown error (file not found, PdfCraft missing) → show the message.

4. Open it for a look if the user asks: `/pdfcraft` and `ui open path=<output>`.
