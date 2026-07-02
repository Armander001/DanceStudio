# DanceStudio — Next Release Task Board

Ticket backlog for the next release of `dance-studio-pro.html`. Each ticket is written so a
coding agent can pick it up cold: context, code anchors, acceptance criteria, and constraints
are all inline. Tickets are grouped into epics and ordered by suggested execution order.

**Read `CLAUDE.md` first.** Non-negotiable constraints for every ticket:

- Plain HTML/CSS/vanilla JS, single file (`dance-studio-pro.html`), no build step, no framework.
- **Do not touch `dance-studio.html`** — it is intentionally frozen.
- Dark theme; Instrument Serif (display) + DM Sans (UI) + JetBrains Mono (numeric); accent `#e8a849`.
- Offline-first: the app must work from a `file://` URL with no network.
- IndexedDB (`DanceStudioProDB`) is the source of truth. Never regress to localStorage for data
  (localStorage is fine for UI preferences like splitter position — see `dsPro.captureLeftPct`).
- Keep the keyboard-driven capture flow intact (Space, ←/→, Shift×10, `,`/`.`, 1–8, C, [/], M, Ctrl+S).
- Manual test = open the file in Chrome from disk, import a local video, exercise the flow.
  There is no test suite; every ticket's acceptance criteria are verified by hand.

**State of the "Current work" list in CLAUDE.md** (audit performed 2026-07-02):

| CLAUDE.md item | Status in code |
|---|---|
| Audio playback (unmuted capture, muted choreo) | ~90 % done — volume slider, mute toggle, M shortcut, choreo unmute-on-play all exist |
| Real-FPS frame stepping + sub-frame fine step | ~80 % done — `detectVideoFps()` + `fineStep()` exist, but detection only triggers on first play |
| YouTube / Instagram import | Not started — only a free-text "Video Source" metadata field exists |
| Routine Manager printed photoreel + audio suggestions | Not started |

---

## Epic 1 — Finish & harden the in-flight features

Small polish tickets that close out the two half-shipped items. Do these first; they de-risk
everything later.

### DS-01 · Capture audio: persistence and pitch preservation
**Size:** S · **Priority:** P1 · **Depends on:** —

**Context.** Capture-tab audio works (`toggleMute` at `dance-studio-pro.html:2055`, `setVolume`
at `:2062`, unmuted default in `attachVideoToPlayer` at `:1947`). Two gaps: volume/mute don't
survive a reload, and slowed playback (`changeSpeed`, `:2071`) chipmunks/drones the audio because
`preservesPitch` is never set.

**Tasks.**
1. Persist volume and muted state to localStorage (`dsPro.volume`, `dsPro.muted`); restore them in
   `attachVideoToPlayer` instead of the hardcoded `v.muted = false` / slider read.
2. Set `video.preservesPitch = true` (and the `webkitPreservesPitch` alias) whenever playback rate
   changes, on both the capture video and `#choreoVideo`. Add a small ♪ toggle next to the speed
   badge to switch pitch-preservation off for users who want tape-style slowdown.
3. Keep the mute button glyph in sync in all paths (currently `attachVideoToPlayer` force-resets it
   to 🔊 even if the user had muted).

**Acceptance.** Reload the page: volume + mute state are as you left them. Play at 0.5×: voice
stays at natural pitch; toggling ♪ restores the old behavior. Mute icon never disagrees with
actual state.

### DS-02 · FPS detection: detect without playback, allow manual override
**Size:** S–M · **Priority:** P1 · **Depends on:** —

**Context.** `detectVideoFps()` (`:2010`) samples `requestVideoFrameCallback` mediaTime deltas and
takes the median of 6 frames — good approach, but it only runs on the `play` event (`:3199`).
A user who only scrubs/frame-steps never gets real FPS, so `skipFrames` (`:2039`) and `fineStep`
(`:2047`) silently use the `FPS = 30` fallback (`:1921`).

**Tasks.**
1. Trigger detection automatically after `loadedmetadata`: briefly `play()` the video muted at
   default rate, collect the 6 samples, then pause and restore `currentTime`/muted state. Guard
   against autoplay rejection (fall back to detect-on-first-play, which already works).
2. Show `~30fps` (with tilde) until detection succeeds, `59fps`-style (no tilde) after — the badge
   plumbing at `:1945` already half-does this; make it consistent.
3. Add a manual override: clicking the fps badge opens a small inline number input; a user-entered
   value wins over detection (useful for VFR phone footage where the median is misleading). Persist
   the override per-video on the `videos` record (needs the DB write in `saveVideoToLibrary` /
   `dbPut('videos', …)` — no schema version bump required, records are schemaless objects).
4. Snap detected values to common rates when within 1 fps (23.976→24, 29.97→30, 59.94→60) to avoid
   drift accumulating over long frame-step runs.

**Acceptance.** Load a 60 fps clip, never press play, hit → : the step is 1/60 s (verify with the
time display, `:2077`). Badge shows the tilde only pre-detection. Clicking the badge lets you type
25, and frame steps become 40 ms.

### DS-03 · Choreography playback: gapless-ish transitions and audio fades
**Size:** M · **Priority:** P2 · **Depends on:** DS-01

**Context.** `playChoreo()` (`:3086`) sets `video.src`, seeks, and plays for each bar. Each bar
boundary re-assigns `src` → visible black flash + audio pop, and the `sleep(barMs)` timer drifts
against the video clock. Audio state handling on autoplay-block is at `:3135`.

**Tasks.**
1. Cache object URLs per videoId for the duration of playback (a `Map` outside the loop) so bars
   reusing the same source video skip the `src` reassignment entirely — just seek.
2. Ramp volume down ~60 ms before each bar end and back up after the seek (simple
   `video.volume` steps via rAF are fine; no WebAudio graph needed) to kill the pop.
3. Replace the fixed `sleep(barMs)` with a deadline computed from a single `performance.now()`
   playback epoch (`epoch + (barIndex+1) * barMs`), so metronome clicks and bar advances don't
   accumulate drift over a long loop.
4. Keep the existing behavior contract: choreo video starts muted (`:1342`), unmutes on user-initiated
   play, falls back to the "click anywhere to enable sound" hint on autoplay rejection.

**Acceptance.** A 4-bar loop over one source video plays with no black flashes and no audio pops;
after 20 loop iterations the metronome accent still lands on the bar change (no drift).

---

## Epic 2 — External video import (YouTube / Instagram)

**Architecture decision (read before implementing).** The app is offline-first, client-side, and
CORS makes it impossible to fetch YouTube/Instagram media from browser JS — and an embedded iframe
player can't feed frame capture (tainted canvas, no frame access). So the import path is a
**sidecar downloader script + first-class in-app import flow**, mirroring the existing
`export-to-obsidian.sh` sidecar pattern. Do **not** attempt in-browser downloading, and do not add
any network calls to the HTML file.

### DS-04 · `fetch-video.sh` — yt-dlp sidecar downloader
**Size:** S · **Priority:** P1 · **Depends on:** —

**Tasks.**
1. New repo file `fetch-video.sh`, style-matched to `export-to-obsidian.sh` (bash, defensive,
   commented). Usage: `./fetch-video.sh <url> [output-dir]` (default `~/Downloads/DanceStudio`).
2. Wrap `yt-dlp`: check it's installed (print install hint if not), download best mp4 ≤1080p
   (`-f "bv*[ext=mp4][height<=1080]+ba[ext=m4a]/b[ext=mp4]"`), name the file from the video title,
   and write a sidecar `<name>.source.json` containing `{ "sourceUrl", "title", "uploader",
   "downloadedAt" }` from yt-dlp's metadata (`--print-json` or `--write-info-json` trimmed).
3. Works for YouTube URLs and Instagram reel URLs (both are plain yt-dlp extractors); print a clear
   error for unsupported URLs. Note in comments: user is responsible for only downloading content
   they have rights to use.
4. Print a final line telling the user to drag the file into the Capture tab drop zone.

**Acceptance.** `shellcheck fetch-video.sh` is clean; running with no args prints usage; running
with a YouTube URL on a machine with yt-dlp produces `Title.mp4` + `Title.source.json`.

### DS-05 · In-app "Import from URL" flow + source metadata on video records
**Size:** M · **Priority:** P1 · **Depends on:** DS-04

**Context.** Video import lives in `loadVideoFile` (`:1923`) / `saveVideoToLibrary` (`:1588`);
the drop zone is `#dropZone` (`:1090`); the library video list renders in `renderLibrary` (`:1701`)
using `.video-row`. The moves form already has a free-text `meta_videoSource` field (`:1242`).

**Tasks.**
1. Add an "Import from URL" button in the Library toolbar and next to the Capture drop zone. It
   opens a modal that: accepts a pasted URL, shows the one-liner to run
   (`./fetch-video.sh <their-url>` with the URL substituted, plus a copy button), and explains the
   drag-back-in step. This is a guided flow, not a network call.
2. When a video file is dropped/browsed and a matching `<name>.source.json` is dropped alongside it
   (multi-file drop) — or its JSON is pasted into the modal — attach `sourceUrl`, `sourceTitle`,
   `uploader` to the `videos` record in `saveVideoToLibrary`.
3. Surface the source: `.video-row` shows a small link-out icon + hostname when `sourceUrl` exists;
   the Capture metadata panel pre-fills `meta_videoSource` from the attached video's `sourceUrl`.
4. Extend `exportDatabaseBackup` / `importDatabaseBackup` (`:2579` / `:2606`) round-trip to preserve
   the new fields (they already serialize whole records, so this is a verify-not-rewrite task).

**Acceptance.** Paste a URL → modal shows a copyable command. Drop `clip.mp4` + `clip.source.json`
together → library row shows the YouTube hostname and links out. Backup → wipe → restore keeps the
source metadata.

---

## Epic 3 — Routine Manager: printable photoreel + audio-assisted counts

### DS-06 · Printable photoreel of a choreography
**Size:** L · **Priority:** P1 · **Depends on:** — (parallel-safe with Epic 1/2)

**Context.** This is the "printed photoreel of steps from left to right with a small note at the
bottom of each step" feature. All the data already exists: choreography bars reference moves
(`state.currentChoreo.bars`, normalized by `normalizeBar` `:2797`), moves hold per-step snapshots
(dataURL images) and per-step notes (`setStepNote` `:2270`), and `computeSetTimeWindow` (`:2807`)
maps a bar to its rhythm set.

**Tasks.**
1. Add a "🖨 Photoreel" button to the Choreography tab toolbar. It opens a dedicated print view —
   implement as a full-screen overlay `<div id="photoreelView">` inside the same file, plus a
   `@media print` stylesheet that hides the app shell and shows only the overlay.
2. Layout: one row per bar, left-to-right cells for each count (salsa renders 1-2-3·5-6-7 with the
   4/8 pause cells collapsed to thin spacers; bachata renders all 8 — reuse `SALSA_STEPS`/
   `BACHATA_STEPS` `:1497`). Each cell = snapshot image (first snapshot of that step in the bar's
   rhythm set), count number, and the step note in small text under the image. Empty steps get a
   dashed placeholder cell. Bar header shows bar number + bar/move name.
3. Print header: choreography name, style badge, BPM, date. Print in light-on-white — the print
   stylesheet must invert the dark theme (black text on white paper, accent kept for count numbers).
4. Page behavior: `break-inside: avoid` per bar row; A4/Letter landscape hint via `@page { size:
   landscape }`. Long routines flow across pages cleanly.
5. Escape hatch: an "Export HTML" button on the overlay that serializes the photoreel (images are
   already dataURLs) into a standalone downloaded `.html` file, for users who want to archive or
   print elsewhere.

**Acceptance.** Build a 4-bar salsa choreo with captured snapshots and notes → Photoreel → Ctrl+P
preview shows white-background landscape pages, one row per bar, notes under each image, no bar
split across pages. The exported HTML opens standalone with all images intact.

### DS-07 · Audio-derived count suggestions (beat detection)
**Size:** L · **Priority:** P2 (stretch) · **Depends on:** DS-02 recommended, not required

**Context.** "Suggestions can come from the audio of the video if applicable." Goal: when a video
has a clear musical beat, help the user place counts 1–8 by suggesting timestamps, instead of
hunting frame by frame.

**Tasks.**
1. Analysis: decode the video's audio through `OfflineAudioContext` (`decodeAudioData` on the video
   blob's ArrayBuffer — works for mp4/AAC in Chrome). Compute an onset-strength envelope (rectified
   spectral flux or simple RMS-derivative on ~1024-sample hops) and estimate BPM by autocorrelating
   the envelope in the 60–130 BPM band (salsa ~160–220 half-time / bachata ~108–152 — clamp and
   offer ×2 / ÷2 correction buttons since octave errors are the classic failure mode).
2. All computation stays client-side and lazy: run only when the user clicks "Analyze audio" in the
   Capture tab; show a progress state; cache the result on the `videos` record so re-opening is
   instant. Videos with no audio track fail gracefully to a "no audio detected" note.
3. UI: render detected beats as tick marks on the capture timeline (`#timeline`, `:1111`). Add a
   "snap to beat" toggle — when on, `skipFrames`/timeline scrubs settle on the nearest beat. Add
   "Suggest counts" which, from the current playhead as count 1, pre-seeks each subsequent beat and
   lets the user confirm-capture each step (C key flow unchanged; this only drives the playhead).
4. In the Choreography tab, when a choreo's BPM field is empty, offer the analyzed BPM of the first
   bar's source video as a one-click fill.

**Acceptance.** On a bachata clip with clear music: Analyze shows a BPM within ±3 of the true tempo
(or exactly ×2/÷2, correctable with one click); beat ticks visibly align with the music; "Suggest
counts" steps the playhead beat-by-beat. On a silent clip: clean "no audio" message, no console
errors.

---

## Epic 4 — Visual refresh

### DS-08 · Interface refresh pass (design liberties granted)
**Size:** M–L · **Priority:** P2 · **Depends on:** land after Epics 1–3 to avoid rebase pain

**Context.** The owner has explicitly allowed a cleaner interface. Stay inside the CLAUDE.md
identity (dark, Instrument Serif / DM Sans / JetBrains Mono, accent `#e8a849`) but tighten the
execution. Current rough edges: emoji glyphs as button icons (🔊 ⏪ 💾 🗑 at `:1081–:1126`),
inconsistent inline styles scattered through the markup, dense borders everywhere, three
different toolbar treatments across the tabs.

**Tasks.**
1. **Icon system.** Replace all emoji-in-button glyphs with a single inline SVG sprite
   (`<symbol>`/`<use>`) defined once at the top of `<body>`: play/pause, frame-step, fine-step,
   mute states, save, delete, export, print, link-out. Monoline 1.5 px stroke to match the existing
   drop-zone SVG (`:1091`). Emoji may survive only in toasts.
2. **Surface hierarchy.** Reduce border noise: keep 1 px borders on interactive elements, switch
   passive containers to background-contrast only (`--surface` steps). Introduce a subtle elevation
   shadow token for overlays/modals.
3. **Toolbar unification.** Library toolbar, capture banner, and choreo toolbar become one shared
   `.toolbar` pattern: same height, same padding rhythm, actions right-aligned, titles in
   Instrument Serif.
4. **Type & spacing scale.** Codify the ad-hoc font sizes (9/10/11/12/13/18/20/22 px currently)
   into ~5 CSS custom properties; sweep inline `style=` font-size/color attributes in the markup
   into classes.
5. **States.** Add `:focus-visible` rings (accent, 2 px offset) on all interactive elements —
   currently keyboard users get nothing. Unify hover treatments. Style the native `<select>`s and
   checkboxes to match the theme.
6. **Empty states.** Give Library/Capture/Choreo empty states one consistent component (icon +
   serif headline + hint + primary action), replacing the current mixed treatments.
7. Do **not** change keyboard shortcuts, layout structure (tabs, capture splitter), or any data
   flow. This is a presentation-only ticket; if you're editing something inside a `<script>` tag,
   stop.

**Acceptance.** Zero emoji inside `<button>` elements; tabbing through the app shows a visible
focus ring everywhere; the three tab toolbars are visually identical in rhythm; before/after
screenshots attached to the PR. All keyboard shortcuts still work.

---

## Epic 5 — Housekeeping

### DS-09 · Offline-first compliance: vendor JSZip and the fonts
**Size:** S · **Priority:** P1 · **Depends on:** — (do early; it's a stated constraint violation)

**Context.** CLAUDE.md mandates "no network calls", but the file loads JSZip from cdnjs (`:7`) and
fonts from Google Fonts (`:9`). Offline, zip export breaks and typography silently falls back.

**Tasks.**
1. Inline JSZip (minified, ~100 KB) into the file inside its own `<script>` tag with a version
   comment, replacing the CDN tag. Verify `exportObsidianZip` (`:2553`) and backup export still work.
2. Fonts: either subset + base64-embed WOFF2 for the three families (weights actually used only),
   or — if the size cost is judged too high — declare a deliberate local fallback stack
   (`Georgia/serif`, `system-ui`, `ui-monospace`) and remove the `@import` so offline rendering is
   intentional rather than accidental. Decide in the PR description; embedding is preferred if the
   total file stays under ~2.5 MB.
3. Add a one-line "fully offline, no CDN" note to CLAUDE.md's pro-version section once true.

**Acceptance.** DevTools → Network → "Offline", hard reload from `file://`: no failed requests,
zip export produces a valid archive, fonts render as designed (or as the documented fallback).

### DS-10 · Update CLAUDE.md "Current work" after each epic lands
**Size:** XS · **Priority:** P3 · **Depends on:** all above

Whoever lands the last ticket of an epic updates CLAUDE.md: move the item out of "Current work",
document new files (`fetch-video.sh`), new DB record fields (`sourceUrl`, fps override, audio
analysis cache), and the photoreel feature under the pro-version section. Keep it as terse as the
existing doc.

---

## Suggested sequencing

```
Wave 1 (parallel): DS-01, DS-02, DS-04, DS-09
Wave 2 (parallel): DS-03, DS-05, DS-06
Wave 3:            DS-07 (stretch), DS-08
Wave 4:            DS-10
```

One ticket = one branch = one PR. Branch naming: `claude/ds-NN-short-slug`. Every PR must state
how it was manually verified (which video, which browser) — there is no CI safety net here.
