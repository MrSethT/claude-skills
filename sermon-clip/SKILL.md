---
name: sermon-clip
description: Make the weekly "Remembering What We've Heard" sermon short, in steps with the user's review between them - (1) read the latest service transcript from Mux and suggest several sermon sections, (2) download the chosen section in HD from Mux, drop it into the Remembering FilmCraft project (bridge mode), face-track the preacher in EffectCraft and stop for the user to review the tracking, then apply it in FilmCraft and stop again for the user to review the edit, (3) render it to the output folder for the year with a short name, (4) add WithSubtitles captions. Use when the user runs /sermon-clip or asks for a sermon clip, short, reel, highlight, or "Remembering" video from today's / the latest service. Optional arguments - a Mux .vtt URL, playback ID or asset ID, or "continue" to pick up at the next step.
argument-hint: "[mux .vtt url | playback id | asset id | continue]"
---

# Sermon short: Mux → FilmCraft "Remembering" project → output + captions

Work in **steps and stop after each one** for the user. Never run step 2 before the user picks a
section, and never render (step 3) before the user says the FilmCraft edit is reviewed — the
automatic face tracking sometimes needs fixing by hand.

Scripts in this folder (`%USERPROFILE%\.claude\skills\sermon-clip\`, PowerShell):
`get-transcript.ps1` (Mux captions → timestamped text), `get-section.ps1` (HD section from Mux),
`remembering.ps1` (loads the section into the FilmCraft project), `facetrack.ps1` (tracks the
preacher's face in EffectCraft → Motion keyframes in FilmCraft), `render.ps1` (MP4 to the output
folder), `ws-captions.ps1` (WithSubtitles captions), `fc-lib.ps1` (shared FilmCraft helpers).

Fixed places:
- FilmCraft project (the template, reused every week):
  `G:\My Drive\GSBC\Videos\Remembering What\Remembering_16x9_V4.fcproj`
- Output: `G:\My Drive\GSBC\Videos\Remembering What\output\<year>\` — `<name>.mp4` and
  `<name> withsubtitles.mp4`, where `<name>` is one short lowercase word (past names: good, wall,
  thorny, pain, lost, praise, shallow…). Check the folder so the name isn't already taken.

Never change the frame rate anywhere: no fps filters, no `-r`, nothing that converts 29.97.

## Step 1 — Suggest sections (then stop)

1. **Find the latest service** with the Mux `execute` tool (load it with ToolSearch `mux execute`;
   if missing see the sign-in notes in the `youtube-to-mux` skill):
   ```ts
   async function run(client) {
     const page = await client.video.assets.list({ limit: 25 });
     return page.data.map((a: any) => {
       const t = (a.tracks || []).find((t: any) => t.type === 'text' && t.status === 'ready');
       const pb = (a.playback_ids || []).find((p: any) => p.policy === 'public');
       return { id: a.id, created: new Date(Number(a.created_at) * 1000).toISOString(),
                minutes: Math.round((a.duration || 0) / 60), live: !!a.live_stream_id,
                playback_id: pb?.id, track_id: t?.id,
                mp4: a.static_renditions?.files?.map((f: any) => f.name) };
     });
   }
   ```
   Take the newest `live` asset over ~30 min with a `track_id` and `playback_id`. If its captions
   aren't ready yet, say so and stop (they arrive a few minutes after the stream ends). A user-given
   `.vtt` URL / playback ID / asset ID overrides this.
2. **Transcript**:
   `& "$env:USERPROFILE\.claude\skills\sermon-clip\get-transcript.ps1" -PlaybackId <id> -TrackId <track>`
   and read the whole `txt` it reports (~200 lines, `[h:mm:ss] text`).
3. **Mark the sermon's bounds**: it starts at "open your Bibles…" and ends at **"heads are bowed"**
   (or "heads bowed", "bow your heads", "every head bowed") where the invitation begins. **Never
   pick anything after "heads are bowed"**: during and after the altar call the wide camera is live,
   the preacher walks around small in the frame and people are moving (tried 2026-11-15 — unusable).
4. **Read the whole sermon and find its main point said memorably.** The best clip is usually the
   preacher's **thesis statement — the sermon's big idea in one or two quotable sentences** —
   wherever it falls (it does not need the verse with it). It is often early, right after the
   opening illustration ("…but I do know this: that the basis of true humility and the basis of true
   thankfulness is to remember that we have gotten to where we have in life with help, and
   especially with the help of God…" — 2026-11-15, 0:27:54, chosen over every closing line). Also
   weigh the closing summary just before "heads are bowed" (the user's own habit). Look for: a
   principle stated plainly ("the basis of…", "the key to…", "what makes… is…"), the main point
   restated memorably, personal testimony, grace that wasn't deserved, a line people would
   repeat. A line that only repeats the verse is too flat on its own; an illustration that needs its
   setup doesn't stand alone. Don't settle for the first decent line: list several candidates from
   across the sermon and compare before choosing.
   Keep the thought complete: end where the sentence's idea ends, even if the transcript splits it
   across cues (e.g. "…the provider of every beneficial blessing. That we have received in this
   lifetime." — the user had the clip extended to include the last sentence). Check the audio for
   the real pause with `ffmpeg -ss <start> -i https://stream.mux.com/<id>/high.mp4 -t <len> -vn
   -af silencedetect=noise=-38dB:d=0.18 -f null -` when the cut point is inside a cue.
5. **Suggest 2–3 cuts, ~14–24 s each, 28 s at most**, best first, one continuous take
   each (the template takes one section; don't stitch distant sentences together). Each should start at the
   start of a sentence and end on the strongest line. For each give: the time range (exact cue
   times from the `.vtt`, start **0.5 s before the first word** — find the word's real onset with
   silencedetect, since cue times are loose — so his voice's 0.5 s fade-in (remembering.ps1) ends
   just as he speaks (user's wish, 2026-11-22); if the previous word ends less than 0.5 s before,
   start right after it ends instead. End ~0.5 s after the last word — less if
   the next sentence starts sooner), length, the words verbatim in a block quote, and one line on
   why it moves people. Skip anything already made from this service (check `output\<year>`).
   **Why short:** the template adds 4.4 s, so a 24 s section publishes at about 28 s and a 28 s one at
   about 33 s. On YouTube (22 shorts, Jul 21 – Dec 15, 2026) published length vs median views was:
   28 s or less → 760 (4 of 4 clips over 400), 29–33 s → 505 (5 of 9), 34 s or more → 176 (1 of 9).
   It is a moderate link from a small sample, so the strength of the line still comes first: between
   two equally strong cuts take the shorter, trim set-up before trimming the thought, and go past
   28 s only for an exceptional line, saying so and why ("When God Says No", 40 s, got 1,399).
6. **Stop** and ask which one (or other times). Keep the playback ID handy for step 2.

## Step 2 — Build it in FilmCraft (then stop for review)

1. **Start FilmCraft in bridge mode** with the `/filmcraft` skill steps (the visible app launched
   with `--control 9878`, so the user can review and edit in the same window this skill drives).
   If a FilmCraft window is open without the bridge, ask before closing it. Also start EffectCraft
   with its bridge (`/effectcraft` skill steps, port 9877) for the face tracking below.
2. **HD section from Mux** (allow ~3 min):
   ```
   & "$env:USERPROFILE\.claude\skills\sermon-clip\get-section.ps1" -PlaybackId <id> -Start <h:mm:ss.fff> -End <h:mm:ss.fff>
   ```
   It reads just that part of Mux's 1080p MP4 (`high.mp4`, falling back to the HLS stream) with
   3-second handles, into `%USERPROFILE%\Videos\Sermon Clips\<date> sermon section.mp4`, and
   prints `file`, `sourceInFrames`, `audioFrames`.
3. **Load it into the project** (opens the V4 project if needed; ~10 s):
   ```
   & "$env:USERPROFILE\.claude\skills\sermon-clip\remembering.ps1" -Video "<file>" -SourceInFrames <sourceInFrames> -AudioFrames <audioFrames>
   ```
   It replaces last week's sermon picture and sound in the **Remembering** sequence and rebuilds
   everything that depends on the length — the picture's 24-frame fade to the church sun shot, the
   outro green bar / white rule / ganttstreetbaptist.org title, and the hymn bed (fade in, ducked
   to ~-17 dB under the sermon, back up for the outro) — then saves. The Intro sequence ("REMEMBERING
   WHAT WE'VE HEARD") doesn't change.
4. **Track the preacher's face in EffectCraft** (always, before the user sees anything; allow ~5 min).
   First look at the section's frame at `sourceInFrames` (e.g. `ffmpeg -i <file> -vf "select='eq(n\,90)',scale=640:-1" -frames:v 1 x.png`)
   and find his head. The default `-MaskRect` (760,160,300,300) only fits the usual pulpit
   close-up camera. If the clip is from the wide camera or he isn't at the pulpit (altar time,
   walking), pass `-MaskRect x,y,w,h` around his head in source pixels — a wrong starting mask
   makes the tracker follow the pulpit or a congregation member, and can time out.
   ```
   & "$env:USERPROFILE\.claude\skills\sermon-clip\facetrack.ps1" -Phase track -Video "<file>" -SourceInFrames <sourceInFrames> -Frames <audioFrames + 30>
   ```
   It opens the section in the bridged EffectCraft window as comp **facetrack**, with an ellipse
   mask on the layer that the MediaPipe face tracker moves to follow the preacher's face (one
   mask-path keyframe per tracked frame), saves it to `%TEMP%\sermon-facetrack\track.ecproj`, and
   parks the playhead where the clip starts (the section has a 3 s handle before it). Its JSON gives
   `coverage` and `gaps` (clip frame ranges where the face was lost). High coverage doesn't prove
   it followed the right person: render 3 frames of the comp (`effectcraft-cli --bridge 9877
   render-frame --comp facetrack --frame <n> --max-side 640 --out x.png`; with the mask applied
   only the tracked area shows) and check the mask sits on his head in the same frames of the source.
   **If tracking is poor** (coverage under ~0.8, e.g. he reads with his head down) and he stays in
   one place, offer a fixed crop instead (2026-11-15's chosen clip used one): read the tracker's x
   positions, take the middle of his head's range `cx` (source pixels) — not a guess from a few
   frames — and set Motion position x = `540 - (cx - 960) * 1.78` on the V2 clip
   (`effects.setParam`, effect `motion`, param `position`, value `@(x, 960)`), then check 5 frames.
   Skip steps 5–6 if the user agrees.
5. **Stop for the tracking review in EffectCraft.** Tell the user the comp to look at, where the
   clip starts (`clipStartsAtSeconds`), the coverage, and any gaps. They scrub it and fix the mask
   where it drifts: move the mask on bad frames, or delete wrong mask keyframes (gaps are held from
   the last good frame, then smoothed). Coverage under ~0.8 or long gaps are worth pointing out.
   If they ask you to retry, re-run `-Phase track` with a different `-MaskRect` (source pixels
   [x,y,w,h] around the face at the clip start). Wait until they say the tracking is good.
6. **Apply it in FilmCraft:**
   ```
   & "$env:USERPROFILE\.claude\skills\sermon-clip\facetrack.ps1" -Phase apply -Video "<file>" -SourceInFrames <sourceInFrames> -Frames <audioFrames + 30>
   ```
   It reads the mask path back from EffectCraft (with the user's fixes, and saves them), smooths
   the side-to-side path (1.5 s window; `-SmoothFrames` for calmer/livelier), and writes Motion
   position keyframes (x only, every 6 frames) on the sermon clip (V2) so the face stays centred;
   height and scale keep the default pulpit crop (y 960, 178%). It never lets the frame edge
   show, and it saves the project. If the face was never found, leave the default crop and tell the
   user it needs framing by hand.
   **Side camera:** its own picture has an 8 px black strip with a gray dash along the bottom, so the
   default crop shows it. Pass `-Scale 180 -Position 494,970` to `remembering.ps1` and
   `-Scale 180 -PosY 970` to `-Phase apply` (2026-12-20). On any camera, check that the top and
   bottom rows of the exported frames are picture, not black or the sky shot.
7. **Show frames** of the tracked result: export 4–5 frames spread across the sermon (start,
   quarter, middle, three-quarters, just before the fade) with
   `Fx 'file.exportFrame' @{ path=...png; format='png'; target='program'; sequence=<sequence>; time=(F2T <frame>) }`
   after dot-sourcing `fc-lib.ps1`, put them side by side, and look at them yourself first. If the
   face is clearly off-centre or cut off, re-run `-Phase apply` with a different `-SmoothFrames`
   (or go back to the EffectCraft review) before showing the user.
8. **Stop for the edit review.** First make sure the playhead is on the first frame (the scripts
   do this; if you exported frames or edited afterwards, run `Fx 'playhead.set' @{ frame = 0 }`).
   Tell the user the project is open in FilmCraft (the bridged window) on the
   Remembering sequence, the sermon is the clip on V2 with face-tracking keyframes on Motion
   Position, and give the tracking coverage. They can play it there, nudge or delete keyframes,
   move/scale it, or trim. Ask them to say when it's reviewed. If they ask you to change the framing,
   edit the V2 clip's Motion keyframes (`effects.setParam`, effect `motion`) and show frames again.

## Step 3 — Render (after the user approves)

1. Pick the short name (one lowercase word from the clip's main idea; confirm with the user if
   unsure; must not exist in `output\<year>`).
2. Render (allow ~5 min):
   ```
   & "$env:USERPROFILE\.claude\skills\sermon-clip\render.ps1" -Name <name>
   ```
   It saves nothing over existing files and exports the Remembering sequence with the
   "Match Source – Adaptive High Bitrate" H.264 preset (1080×1920, 29.97, same as the sequence).

## Step 4 — Captions (WithSubtitles)

```
& "$env:USERPROFILE\.claude\skills\sermon-clip\ws-captions.ps1" -Video "G:\My Drive\GSBC\Videos\Remembering What\output\<year>\<name>.mp4"
```
Run it in the background with a 10-minute timeout (the app's speech recognition takes ~5 min). It
makes `<name> withsubtitles.mp4` next to the render in the user's starred WithSubtitles style
("Remember": Bebas Neue, uppercase, white with black outline, word fade-in — the look of earlier
weeks), at the source frame rate.
- Read the `preview` image and the `groups` it prints; fix misheard words (names, scripture
  references) with the WithSubtitles CLI (`C:\Program Files\WithSubtitles\bin\withsubtitles.exe`,
  every command takes `--help`/`--json`): `project <id> transcription get --view text --json > t.json`,
  edit only the `text` values, `project <id> transcription update --input t.json --json`, then
  `project <id> export --output "<file>" --resolution 1080 --framerate original --audio 192k --overwrite --json`.
- The project stays in WithSubtitles, so the user can open it there (`project <id> open`) to tweak.

## Report (after step 4)

- The two files as links, the clip's time range in the service, the quote, and the WithSubtitles
  project ID.
- A suggested post caption (1–2 sentences + scripture reference + 2–4 hashtags such as
  #GanttStreetBaptist) in a fenced code block. Don't post anything; the user does that.
