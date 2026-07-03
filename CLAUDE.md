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
- `videos` — video blobs + generated thumbnail data URLs
- `moves` — rhythm sets, metadata, `isTemplate` flag, `videoId` ref
- `choreographies` — bars array of move IDs, bpm, style

Backup/restore is JSON with videos base64-encoded. **IndexedDB is the source of truth — do not regress to localStorage.**

Seed templates (`SEED_TEMPLATES` in the HTML — cross-body lead, he/she turn, etc.) are empty-snapshot placeholders the user fills in with their own captures.

Fully offline: JSZip 3.10.1 and all three font families (latin subset, weights actually used) are vendored inline — no CDN or Google Fonts network calls remain.

### `export-to-obsidian.sh`
Bash sidecar that takes a `project.json` exported from the SIMPLE version and copies markdown + attachments into an Obsidian vault. Reads a single-move JSON shape: `{ state: { rhythmSets, style, moveName }, metadata: {...} }`. If the pro version ever emits compatible JSON, preserve this shape.

## Design constraints

- **No framework.** Plain HTML / CSS / vanilla JS. Keep it one file per app.
- **Dark theme.** Instrument Serif (display) + DM Sans (UI) + JetBrains Mono (numeric). Accent `#e8a849`.
- **Offline-first.** Everything runs from a local file URL; no network calls.
- **Keyboard-driven capture.** Space = play/pause, ←/→ = frame step (Shift = ×10), 1–8 = select step, C = capture, [/] = rhythm set, Ctrl+S = save.

## Current work

- Audio playback for the capture video (muted by default in the choreo tab; unmuted + volume control on the capture tab).
- Frame-accurate stepping — detect the loaded video's real FPS instead of assuming 30; add a sub-frame fine-step for slow-motion footage.
- Loading of youtube videos and instagram reels to chop them up aswell into a dance routine manager.
- Dance Routine Manager where I can get a printed photoreel of steps from left to right with a small note at the bottom of each step if it's there. Suggestions can come from the audio of the video if applicable. 
