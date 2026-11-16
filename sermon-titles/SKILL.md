---
name: sermon-titles
description: Get the latest service transcript from Mux (the newest live-stream recording's generated captions), find the sermon portion, and suggest several sermon titles. Use when the user runs /sermon-titles or asks for sermon title ideas from today's / the latest service, sermon, or Mux transcript. An optional argument can be a Mux .vtt URL, playback ID, or asset ID to use instead of the latest.
argument-hint: "[mux .vtt url | playback id | asset id]"
---

# Latest Mux transcript → sermon title ideas

The church's Sunday services are live-streamed to Mux; each stream becomes an asset with a
generated English caption track (WebVTT). The transcript is public at
`https://stream.mux.com/<public playback id>/text/<text track id>.vtt`.

## Steps

1. **Find the transcript.**
   - If the user gave a full `.vtt` URL, use it and skip to step 2.
   - Otherwise load the Mux tools with ToolSearch (`mux execute`). If they're missing, see the
     sign-in notes in the `youtube-to-mux` skill (`claude mcp get mux`, `/mcp` → mux), or ask
     the user to paste the .vtt URL.
   - Run with `execute` (pass the asset ID if the user gave one; a playback ID can be looked up
     with `client.video.playbackIds.retrieve(id)` → `object.id`):
     ```ts
     async function run(client) {
       const page = await client.video.assets.list({ limit: 25 });
       const rows = page.data.map((a: any) => {
         const t = (a.tracks || []).find((t: any) => t.type === 'text' && t.status === 'ready');
         const pb = (a.playback_ids || []).find((p: any) => p.policy === 'public');
         return { id: a.id, created: new Date(Number(a.created_at) * 1000).toISOString(),
                  minutes: Math.round((a.duration || 0) / 60), live: !!a.live_stream_id,
                  title: a.meta?.title, playback_id: pb?.id, track_id: t?.id };
       });
       return rows;
     }
     ```
   - Pick the **newest** asset that has a `track_id` and a `playback_id` and looks like a
     service: from a live stream (`live: true`) and longer than ~30 minutes. Skip short clips.
     If the newest service has no ready text track yet (captions take a few minutes after the
     stream ends), say so and offer the previous service instead. If two services are close
     together (e.g. a stream that was restarted), mention it and use the newer unless it is
     much shorter.

2. **Download and compact it** (PowerShell):
   ```
   & "$env:USERPROFILE\.claude\skills\sermon-titles\get-transcript.ps1" -PlaybackId <playback id> -TrackId <track id>
   ```
   (or `-Url <vtt url>`). It prints JSON with `txt`, the transcript as ~15-second lines
   `[h:mm:ss] text`. Read the whole `txt` file (about 200 lines for an hour).

3. **Find the sermon.** A service runs: welcome → congregational songs → announcements →
   special music → greeting / "Amazing Grace" → **sermon** → invitation at the altar → closing
   song → dismissal. The sermon usually starts where the pastor says "open your Bibles to…"
   (an opening illustration may come right after), and ends where he moves into the invitation
   ("heads are bowed", "come to the altar"). Song lyrics in the transcript are often garbled;
   ignore them. Note the start/end times, the main text (book chapter:verse), and the outline
   (points like "First…", "Secondly…", "Number one…").

4. **Find the sermon's own key phrase.** Before writing titles, list the phrases the preacher
   keeps coming back to for his *main application* — what he wants people to have or do, not the
   text itself. Count repeats across the whole sermon. (2026-11-15: the text was James 1:17, but
   the heart of it was "a genuine spirit of thankfulness", said several times; the title the user
   chose was **"An Unshakable Spirit of Thankfulness"**, which beat every verse-based title.)
5. **Suggest titles.** Give 6–8 titles that a Baptist congregation would recognize as a sermon
   title, each with a one-line reason tied to the transcript. **Lead with titles built on that key
   phrase**, lifted with one strong, true word that fits what he preached (unshakable, genuine,
   grateful, lasting…) — that is usually the top pick. Then mix in:
   - one from a memorable line or the main illustration,
   - a short punchy title (2–4 words),
   - at most one built on the verse's own words (KJV phrasing); verse-only titles tend to be flat,
   - one that names the outline ("Three Reasons to…") only when the points are the point.
   Keep them faithful to what was preached — no clickbait, nothing the sermon didn't say.
   Mark your top pick.

## Report

- One line: which recording (date, Mux asset ID), sermon time range (e.g. 0:26:06–0:54:45),
  and the text (e.g. James 1:17).
- A 2–3 sentence summary of the sermon with its outline points.
- The titles as a numbered list, top pick first and marked **(top pick)**.
- If the transcript was ambiguous about the sermon boundaries, say so briefly.
