#!/bin/bash
# ═══════════════════════════════════════════════════════════
# Dance Studio → Video Fetch Sidecar
# ═══════════════════════════════════════════════════════════
# Usage:
#   ./fetch-video.sh <url> [output-dir]
#
# Downloads a single YouTube or Instagram reel URL as an
# mp4 (<=1080p) using yt-dlp, and writes a small
# "<name>.source.json" sidecar next to it recording where the
# clip came from. This is the sidecar half of the "external
# video import" flow described in TASKS.md (DS-04/DS-05):
# DanceStudio itself never makes network calls, so fetching
# happens here, then the resulting files are dragged into the
# Capture tab drop zone of dance-studio-pro.html.
#
# NOTE ON RIGHTS: this script will download whatever URL you
# give it. You are responsible for only downloading content
# you have the rights to use (your own footage, footage you
# have permission to study/practice from, etc). DanceStudio
# does not host, endorse, or redistribute anything you fetch.
#
# Examples:
#   ./fetch-video.sh https://www.youtube.com/watch?v=XXXXXXXX
#   ./fetch-video.sh https://www.instagram.com/reel/XXXXXXXX/ ~/Movies/Clips
# ═══════════════════════════════════════════════════════════

set -euo pipefail

# ─── Colors ───
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info()  { echo -e "${CYAN}ℹ${NC} $1"; }
ok()    { echo -e "${GREEN}✓${NC} $1"; }
warn()  { echo -e "${YELLOW}⚠${NC} $1"; }
err()   { echo -e "${RED}✗${NC} $1" >&2; exit 1; }

usage() {
  echo "Usage: $0 <url> [output-dir]"
  echo ""
  echo "  <url>          A YouTube video URL or Instagram reel URL."
  echo "  [output-dir]   Where to save the video (default: ~/Downloads/DanceStudio)"
}

# ─── Args ───
URL="${1:-}"

if [[ -z "$URL" ]]; then
  usage
  exit 1
fi

OUTPUT_DIR="${2:-$HOME/Downloads/DanceStudio}"

# ─── Dependencies ───
check_deps() {
  if ! command -v yt-dlp >/dev/null 2>&1; then
    echo -e "${RED}✗${NC} yt-dlp is required but was not found on your PATH." >&2
    echo "" >&2
    echo "Install it with one of:" >&2
    echo "  pipx install yt-dlp        (recommended, isolated)" >&2
    echo "  brew install yt-dlp        (macOS/Homebrew)" >&2
    echo "  pip install -U yt-dlp      (any platform with pip)" >&2
    echo "" >&2
    echo "See https://github.com/yt-dlp/yt-dlp for details." >&2
    exit 1
  fi
}

check_deps

# ffmpeg is used by yt-dlp to merge the separate video/audio streams
# our format selector below requests. Not a hard requirement (yt-dlp
# will fall back or error clearly on its own), so just a soft warning.
command -v ffmpeg >/dev/null 2>&1 || warn "ffmpeg not found — yt-dlp needs it to merge video+audio streams. Install: brew install ffmpeg / apt install ffmpeg"

# ─── Prepare output dir ───
mkdir -p "$OUTPUT_DIR"
info "Output directory: $OUTPUT_DIR"

# ─── JSON string escaping (no jq dependency) ───
json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"   # backslash first
  s="${s//\"/\\\"}"   # then double quotes
  s="${s//$'\n'/\\n}" # collapse any stray newlines
  printf '%s' "$s"
}

# ─── Fetch metadata first ───
# This also doubles as our "is this URL supported?" check — yt-dlp
# picks an extractor per-URL, and both YouTube and Instagram reels
# are handled by its built-in extractors with no extra config.
info "Looking up video metadata..."
if ! METADATA=$(yt-dlp --skip-download --no-warnings \
      --print "%(title)s" \
      --print "%(uploader)s" \
      -- "$URL" 2>&1); then
  echo -e "${RED}✗${NC} Could not read this URL with yt-dlp." >&2
  echo "" >&2
  echo "$METADATA" >&2
  echo "" >&2
  echo "This script supports plain YouTube video URLs and Instagram reel URLs" >&2
  echo "(anything yt-dlp has a built-in extractor for). Private/removed videos," >&2
  echo "playlists, and unsupported sites will fail here." >&2
  exit 1
fi

TITLE=$(sed -n '1p' <<<"$METADATA")
UPLOADER=$(sed -n '2p' <<<"$METADATA")
[[ -z "$TITLE" ]] && TITLE="Untitled_Video"

# Build a filesystem-safe base name from the title.
SAFE_NAME=$(printf '%s' "$TITLE" | sed -e 's/[\/\\]/-/g' -e 's/[[:space:]]\+/ /g' -e 's/[<>:"|?*]/_/g')
[[ -z "$SAFE_NAME" ]] && SAFE_NAME="Untitled_Video"

VIDEO_FILE="$OUTPUT_DIR/${SAFE_NAME}.mp4"
SOURCE_JSON="$OUTPUT_DIR/${SAFE_NAME}.source.json"

info "Title: $TITLE"
[[ -n "$UPLOADER" && "$UPLOADER" != "NA" ]] && info "Uploader: $UPLOADER"

# ─── Download ───
info "Downloading (best mp4, <=1080p)..."
yt-dlp \
  -f "bv*[ext=mp4][height<=1080]+ba[ext=m4a]/b[ext=mp4]" \
  --merge-output-format mp4 \
  --no-warnings \
  -o "$VIDEO_FILE" \
  -- "$URL"

[[ -f "$VIDEO_FILE" ]] || err "Expected output file not found after download: $VIDEO_FILE"

ok "Saved video: $VIDEO_FILE"

# ─── Sidecar metadata ───
DOWNLOADED_AT=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

cat > "$SOURCE_JSON" << EOF
{
  "sourceUrl": "$(json_escape "$URL")",
  "title": "$(json_escape "$TITLE")",
  "uploader": "$(json_escape "$UPLOADER")",
  "downloadedAt": "$DOWNLOADED_AT"
}
EOF

ok "Saved metadata: $SOURCE_JSON"

# ─── Summary ───
echo ""
echo -e "${GREEN}═══════════════════════════════════════════${NC}"
echo -e "${GREEN} Download complete!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════${NC}"
echo -e " Video:    ${CYAN}$VIDEO_FILE${NC}"
echo -e " Metadata: ${CYAN}$SOURCE_JSON${NC}"
echo ""
echo -e " ${YELLOW}Next step:${NC} drag \"$(basename "$VIDEO_FILE")\" into the Capture tab drop zone of dance-studio-pro.html."
echo ""
