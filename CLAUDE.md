# DanceStudio

A personal tool for capturing, annotating, and choreographing salsa/bachata dance moves from video. Entirely client-side — two self-contained HTML files, no build step, no server.

## Scope

**Goal:** let one dancer build a library of video-referenced move snapshots, tag them by rhythm step (1–8 counts), and sequence them into short repeating choreography patterns — not full songs.

**Non-goals:** multi-user collaboration, cloud sync, server-side processing, mobile app, real-time motion capture, arbitrary song lengths.

**Dance model:** 8-count bars. Salsa convention skips counts 4 and 8 visually (pause beats), but the bar is still 8 counts wide. Bachata uses all 8 counts with a tap on 4 / 8.

## Files

### `dance-studio.html` — the "simple" version
Single-file app. One move at a time. Captures rhythm-step snapshots from an uploaded video, exports a `project.json` + Obsidian markdown bundle. **Preserved intentionally — do not refactor or add features here.** It's the escape hatch for a minimal flow.

### `dance-studio-pro.html` — the main development target
Single-file app, three tabs:
- **Library** — list of imported videos and saved moves; thumbnails generated on import.
- **Capture** — video player with frame-stepping + scrubbing; per-step snapshot capture; rhythm-set metadata (entry, lead/follow notes, etc.); save as regular move or `isTemplate` for reuse.
- **Choreography** — arrange moves into bars; each bar is 8 count-slots. Playback stitches each move's video window (from snapshot time range) and stretches `playbackRate` to match bar duration at the chosen BPM (clamped 0.5×–2×).

**Storage — IndexedDB `DanceStudioProDB`:**
- `videos` — video blobs + generated thumbnail data URLs. Optional per-record fields: `sourceUrl`/`sourceTitle`/`uploader` (from the URL-import flow), `fpsOverride` (manual frame-rate override), `audioAnalysis` (`{ bpm, beats, analyzedAt }` cached beat-detection result).
- `moves` — rhythm sets, metadata, `isTemplate` flag, `videoId` ref
- `choreographies` — bars array of move IDs, bpm, style

Backup/restore is JSON with videos base64-encoded (whole records, so the optional `videos` fields round-trip). **IndexedDB is the source of truth — do not regress to localStorage** (localStorage is only for UI prefs: splitter position, volume/mute, pitch/snap toggles).

Seed templates (`SEED_TEMPLATES` in the HTML — cross-body lead, he/she turn, etc.) are empty-snapshot placeholders the user fills in with their own captures.

Fully offline: JSZip 3.10.1 and all three font families (latin subset, weights actually used) are vendored inline — no CDN or Google Fonts network calls remain. UI icons are an inline SVG `<symbol>` sprite (defined once after `<body>`, referenced via `<use href="#i-…">`); no emoji inside buttons.

### `fetch-video.sh`
Bash sidecar wrapping `yt-dlp` to bring YouTube / Instagram-reel footage into the offline app (the browser can't fetch cross-origin media itself). Usage: `./fetch-video.sh <url> [output-dir]`. Downloads best mp4 ≤1080p named from the title and writes a `<name>.source.json` sidecar (`sourceUrl`, `title`, `uploader`, `downloadedAt`). The user drags the `.mp4` + `.source.json` together into the Capture drop zone (or pastes the JSON in the "Import from URL" modal) and the app stores the source metadata on the `videos` record.

### `export-to-obsidian.sh`
Bash sidecar that takes a `project.json` exported from the SIMPLE version and copies markdown + attachments into an Obsidian vault. Reads a single-move JSON shape: `{ state: { rhythmSets, style, moveName }, metadata: {...} }`. If the pro version ever emits compatible JSON, preserve this shape.

## Design constraints

- **No framework.** Plain HTML / CSS / vanilla JS. Keep it one file per app.
- **Dark theme.** Instrument Serif (display) + DM Sans (UI) + JetBrains Mono (numeric). Accent `#e8a849`.
- **Offline-first.** Everything runs from a local file URL; no network calls.
- **Keyboard-driven capture.** Space = play/pause, ←/→ = frame step (Shift = ×10), 1–8 = select step, C = capture, [/] = rhythm set, Ctrl+S = save, M = mute, `,`/`.` = fine sub-frame step.

## Shipped

The prior "Current work" list is done:
- **Capture audio** — unmuted with volume control on the Capture tab, muted-until-play on the Choreo tab; volume/mute persist; playback preserves pitch (togglable ♪ for tape-style slowdown).
- **Frame-accurate stepping** — real FPS detected on load (with a play-triggered fallback and a click-to-edit manual override, snapped to common rates); sub-frame fine-step (`,`/`.`).
- **YouTube / Instagram import** — via the `fetch-video.sh` sidecar + in-app "Import from URL" flow; source metadata stored on the video and surfaced in the library.
- **Routine Manager photoreel** — Choreo tab "Photoreel" builds a printable left-to-right reel (snapshot + note per count), with a light print stylesheet and standalone-HTML export.
- **Audio-assisted counts** — client-side beat detection ("Analyze audio") suggests BPM (with ×2/÷2 correction), draws beat ticks on the timeline, offers snap-to-beat and a "suggest counts" playhead walk, and can fill choreo BPM from a video.
- **Visual refresh** — SVG icon system, unified toolbars, type/spacing tokens, focus rings.

## Current work

_(next round — add new ideas here)_
