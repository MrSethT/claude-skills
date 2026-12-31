---
name: youtube-to-mux
description: Download a YouTube video at its highest quality, upload it to the user's Mux account as a new asset through the Mux MCP server, and report its watch page URL on the church site (https://www.ganttstreetbaptist.org/watch/<playback id>). Use when the user runs /youtube-to-mux with a YouTube URL, or asks to copy/move/upload a YouTube video to Mux.
argument-hint: "<youtube url>"
---

# YouTube → Mux asset → watch URL

Scripts in this folder (`%USERPROFILE%\.claude\skills\youtube-to-mux\`) do the local work; the
Mux side goes through the hosted Mux MCP server (`mux`, https://mcp.mux.com, OAuth), whose
`execute` tool runs TypeScript against the Mux SDK in a cloud sandbox. That sandbox
can't read local files, so the file goes up through a Mux **direct upload** URL from this machine.

If no URL was given, ask for one. Only YouTube URLs (youtube.com, youtu.be) are in scope.

## Steps

1. **Check the Mux tools.** Load them with ToolSearch (`mux execute`). If none are found:
   - `claude mcp get mux` says "Needs authentication" → the user has to sign in once. Tell them to
     run `claude` in a terminal, type `/mcp`, pick `mux`, and authenticate (it opens
     dashboard.mux.com to choose the environment), then start a new session here.
   - Not registered → give them:
     `claude mcp add --transport http --scope user mux https://mcp.mux.com`, then sign in as above.
   You can still do step 2 meanwhile so the file is ready.

2. **Download** (PowerShell, timeout 10 min, run in the background for long videos):
   ```
   & "$env:USERPROFILE\.claude\skills\youtube-to-mux\download.ps1" -Url "<youtube url>"
   ```
   It takes the best video + best audio streams (highest resolution, fps, bitrate), merges them
   into an `.mkv` with ffmpeg, and saves to `Downloads\YouTube\<title> [<id>].mkv`. It prints JSON
   with `file`, `bytes`, `title`, `width`, `height`, `fps`, `vcodec`. If it throws that yt-dlp or
   ffmpeg is missing, install with `winget install -e --id yt-dlp.yt-dlp` /
   `winget install -e --id Gyan.FFmpeg` (ask first) and retry. If yt-dlp fails on a format or
   sign-in error, run `yt-dlp -U` and retry once; private or members-only videos can't be done.

3. **Create a direct upload** with the `execute` tool. Read the tool's description for the SDK
   client's variable name (examples use `client`) and adapt. Use the video's title from step 2,
   and `2160p` only when `height` > 1080 (otherwise `1080p`):
   ```ts
   const upload = await client.video.uploads.create({
     cors_origin: '*',
     new_asset_settings: {
       playback_policies: ['public'],
       video_quality: 'plus',
       max_resolution_tier: '2160p',
       meta: { title: '<video title>', external_id: 'youtube:<id>' },
     },
   });
   return { id: upload.id, url: upload.url, status: upload.status };
   ```
   If a field is rejected, check `search_docs` for the current create-upload parameters and
   drop or fix it. Don't print the upload URL in chat (it's a signed write URL).

4. **Upload the file** (PowerShell; allow up to 10 min, background for big files):
   ```
   & "$env:USERPROFILE\.claude\skills\youtube-to-mux\upload.ps1" -File "<file>" -Url "<upload url>"
   ```
   `ok: true` means Mux received it. On failure, report `http_status` and stop.

5. **Wait for the asset** with `execute`, every ~20 s (a long or 4K video can take minutes):
   ```ts
   const up = await client.video.uploads.retrieve('<upload id>');
   if (!up.asset_id) return { upload: up.status, error: up.error };
   const a = await client.video.assets.retrieve(up.asset_id);
   return { asset_id: a.id, status: a.status, playback_ids: a.playback_ids, errors: a.errors,
            duration: a.duration, resolution_tier: a.resolution_tier };
   ```
   Stop when `status` is `ready` (or `errored` → report `errors`). The watch page works once
   there's a public playback ID, but says the video is being prepared until the asset is ready; wait for
   `ready` so the link plays immediately.

6. **Report**: start with the watch page URL alone in a fenced code block (no language tag, no
   other text inside) so it can be copied with one click:
   ````
   ```
   https://www.ganttstreetbaptist.org/watch/<public playback id>
   ```
   ````
   Then the title, resolution, duration, and the Mux asset ID, in two or three lines. Mention the local file in
   `Downloads\YouTube` (keep it; delete only if the user asks).

## Notes

- The church site's `MuxProcessingService` (gsbc repo) works on every asset in the Mux
  environment it uses: it turns on MP4 renditions and generated captions for new assets,
  downloads them to the site, and after a year deletes assets longer than 20 minutes that aren't
  linked to a sermon. If the user signed the MCP server into that same environment, mention this
  once when reporting a long video.
- Only upload videos the user owns or has the right to re-host.
