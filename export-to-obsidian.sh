#!/bin/bash
# ═══════════════════════════════════════════════════════════
# Dance Step Studio → Obsidian Vault Exporter
# ═══════════════════════════════════════════════════════════
# Usage:
#   ./export-to-obsidian.sh <project.json> [vault_path]
#
# This script takes a Dance Step Studio project JSON file
# and exports it directly into your Obsidian vault as a
# markdown note with embedded image attachments.
#
# It supports two modes:
#   1. Direct file write (default) — copies files into vault
#   2. Obsidian CLI mode (--cli) — uses `obsidian` CLI v1.12+
#
# Examples:
#   ./export-to-obsidian.sh cross_body_lead_project.json ~/Documents/MyVault
#   ./export-to-obsidian.sh project.json ~/Documents/MyVault --cli
#   ./export-to-obsidian.sh project.json  # uses OBSIDIAN_VAULT env var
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
err()   { echo -e "${RED}✗${NC} $1"; exit 1; }

# ─── Dependencies ───
check_deps() {
  command -v jq >/dev/null 2>&1 || err "jq is required. Install: brew install jq (macOS) or apt install jq (Linux)"
  command -v base64 >/dev/null 2>&1 || err "base64 is required (should be available on most systems)"
}

# ─── Args ───
PROJECT_FILE="${1:-}"
VAULT_PATH="${2:-${OBSIDIAN_VAULT:-}}"
USE_CLI=false

for arg in "$@"; do
  [[ "$arg" == "--cli" ]] && USE_CLI=true
done

[[ -z "$PROJECT_FILE" ]] && err "Usage: $0 <project.json> [vault_path] [--cli]"
[[ ! -f "$PROJECT_FILE" ]] && err "Project file not found: $PROJECT_FILE"
[[ -z "$VAULT_PATH" ]] && err "Vault path required. Set OBSIDIAN_VAULT env var or pass as argument."
[[ ! -d "$VAULT_PATH" ]] && err "Vault directory not found: $VAULT_PATH"

check_deps

# ─── Parse project ───
info "Reading project: $PROJECT_FILE"

MOVE_NAME=$(jq -r '.metadata.moveName // .state.moveName // "Untitled_Move"' "$PROJECT_FILE")
SAFE_NAME=$(echo "$MOVE_NAME" | tr ' ' '_' | tr -cd '[:alnum:]_-')
STYLE=$(jq -r '.state.style // "salsa"' "$PROJECT_FILE")

info "Move: $MOVE_NAME ($STYLE)"

# ─── Determine paths ───
NOTES_DIR="$VAULT_PATH"
ATTACH_DIR="$VAULT_PATH/attachments"

# Check for vault attachment folder config
if [[ -f "$VAULT_PATH/.obsidian/app.json" ]]; then
  CONFIGURED_ATTACH=$(jq -r '.attachmentFolderPath // "attachments"' "$VAULT_PATH/.obsidian/app.json" 2>/dev/null || echo "attachments")
  if [[ "$CONFIGURED_ATTACH" != "null" && "$CONFIGURED_ATTACH" != "" ]]; then
    ATTACH_DIR="$VAULT_PATH/$CONFIGURED_ATTACH"
  fi
fi

# Create attachment directory if needed
mkdir -p "$ATTACH_DIR"
ok "Attachment folder: $ATTACH_DIR"

# ─── Extract and save images ───
info "Extracting snapshots..."
IMAGE_COUNT=0

# Process each rhythm set and step
NUM_SETS=$(jq '.state.rhythmSets | length' "$PROJECT_FILE")

for ((set_idx=0; set_idx<NUM_SETS; set_idx++)); do
  STEP_KEYS=$(jq -r ".state.rhythmSets[$set_idx] | keys[]" "$PROJECT_FILE" 2>/dev/null)

  for step in $STEP_KEYS; do
    NUM_SNAPS=$(jq ".state.rhythmSets[$set_idx][\"$step\"].snapshots | length" "$PROJECT_FILE")

    for ((snap_idx=0; snap_idx<NUM_SNAPS; snap_idx++)); do
      DATA_URL=$(jq -r ".state.rhythmSets[$set_idx][\"$step\"].snapshots[$snap_idx].dataUrl" "$PROJECT_FILE")

      if [[ "$DATA_URL" != "null" && "$DATA_URL" == data:image/* ]]; then
        IMG_NAME="${SAFE_NAME}_set$((set_idx+1))_step${step}_$((snap_idx+1)).jpg"
        IMG_PATH="$ATTACH_DIR/$IMG_NAME"

        # Extract base64 data after the comma
        echo "$DATA_URL" | sed 's/^data:image\/[^;]*;base64,//' | base64 -d > "$IMG_PATH"
        ((IMAGE_COUNT++))
      fi
    done
  done
done

ok "Saved $IMAGE_COUNT snapshots to $ATTACH_DIR"

# ─── Generate Markdown ───
info "Generating Obsidian note..."

# Build the markdown using jq to extract all metadata
MD_FILE="$NOTES_DIR/${MOVE_NAME}.md"

# Extract metadata fields
DATE=$(jq -r '.metadata.date // ""' "$PROJECT_FILE")
ROLE=$(jq -r '.metadata.role // ""' "$PROJECT_FILE")
RHYTHM_STYLE=$(jq -r '.metadata.rhythmStyle // ""' "$PROJECT_FILE")
LEVEL=$(jq -r '.metadata.level // ""' "$PROJECT_FILE")
MOVE_FAMILY=$(jq -r '.metadata.moveFamily // ""' "$PROJECT_FILE")
INSTRUCTOR=$(jq -r '.metadata.instructor // ""' "$PROJECT_FILE")
CLASS=$(jq -r '.metadata.class_ // ""' "$PROJECT_FILE")
VIDEO_SOURCE=$(jq -r '.metadata.videoSource // ""' "$PROJECT_FILE")
MEMORY_PHRASE=$(jq -r '.metadata.memoryPhrase // ""' "$PROJECT_FILE")
PRACTICE_STATUS=$(jq -r '.metadata.practiceStatus // ""' "$PROJECT_FILE")
ENTRY=$(jq -r '.metadata.entry // ""' "$PROJECT_FILE")
ACTION=$(jq -r '.metadata.action // ""' "$PROJECT_FILE")
EXIT=$(jq -r '.metadata.exit // ""' "$PROJECT_FILE")
CUE=$(jq -r '.metadata.cue // ""' "$PROJECT_FILE")
MISTAKE=$(jq -r '.metadata.mistake // ""' "$PROJECT_FILE")
LEAD_CUE=$(jq -r '.metadata.leadCue // ""' "$PROJECT_FILE")
FOLLOW_CUE=$(jq -r '.metadata.followCue // ""' "$PROJECT_FILE")
HANDS=$(jq -r '.metadata.hands // ""' "$PROJECT_FILE")
BODY_DIR=$(jq -r '.metadata.bodyDir // ""' "$PROJECT_FILE")
FOOTWORK=$(jq -r '.metadata.footwork // ""' "$PROJECT_FILE")
TIMING=$(jq -r '.metadata.timing // ""' "$PROJECT_FILE")
GOOD=$(jq -r '.metadata.good // ""' "$PROJECT_FILE")
UNCLEAR=$(jq -r '.metadata.unclear // ""' "$PROJECT_FILE")
DRILL=$(jq -r '.metadata.drill // ""' "$PROJECT_FILE")
SOCIAL=$(jq -r '.metadata.social // ""' "$PROJECT_FILE")

STYLE_CAP=$(echo "$STYLE" | sed 's/.*/\u&/')
[[ "$STYLE" == "salsa" ]] && MOC="[[Salsa Class]]" || MOC="[[Bachata Class]]"
[[ "$STYLE" == "salsa" ]] && COUNTS="1 2 3 — 5 6 7" || COUNTS="1 2 3 4 5 6 7 8"
[[ "$STYLE" == "salsa" ]] && STEP_LIST="1 2 3 5 6 7" || STEP_LIST="1 2 3 4 5 6 7 8"

cat > "$MD_FILE" << FRONTMATTER
---
Date: $DATE
MoveName: $MOVE_NAME
Style: $STYLE_CAP
Role: $ROLE
RhythmStyle: $RHYTHM_STYLE
Level: $LEVEL
MoveFamily: $MOVE_FAMILY
Instructor: $INSTRUCTOR
Class: $CLASS
VideoSource: $VIDEO_SOURCE
MemoryPhrase: $MEMORY_PHRASE
PracticeStatus: $PRACTICE_STATUS
MOC: $MOC
tags:
  - course
  - dance
  - $STYLE
  - move
---

# Move: $MOVE_NAME

> [!note] Quick Review
> **Name:** $MOVE_NAME
> **Counts:** $COUNTS
> **Entry:** $ENTRY
> **Action:** $ACTION
> **Exit:** $EXIT
> **Cue:** $CUE
> **Memory Phrase:** $MEMORY_PHRASE
> **Mistake:** $MISTAKE

> [!abstract] Overview
> **Role:** $ROLE
> **Rhythm Style:** $RHYTHM_STYLE
> **Level:** $LEVEL
> **Move Family:** $MOVE_FAMILY
> **Practice Status:** $PRACTICE_STATUS
> **Instructor:** $INSTRUCTOR
> **Class:** $CLASS
> **Video Source:** $VIDEO_SOURCE

FRONTMATTER

# Write rhythm sets with embedded images
for ((set_idx=0; set_idx<NUM_SETS; set_idx++)); do
  echo "" >> "$MD_FILE"
  echo "> [!example]- Rhythm Set $((set_idx+1))" >> "$MD_FILE"

  for step in $STEP_LIST; do
    NOTE=$(jq -r ".state.rhythmSets[$set_idx][\"$step\"].note // \"\"" "$PROJECT_FILE" 2>/dev/null || echo "")
    echo "> **$step** Step: $NOTE" >> "$MD_FILE"

    NUM_SNAPS=$(jq ".state.rhythmSets[$set_idx][\"$step\"].snapshots | length" "$PROJECT_FILE" 2>/dev/null || echo 0)
    for ((snap_idx=0; snap_idx<NUM_SNAPS; snap_idx++)); do
      IMG_NAME="${SAFE_NAME}_set$((set_idx+1))_step${step}_$((snap_idx+1)).jpg"
      echo "> ![[${IMG_NAME}]]" >> "$MD_FILE"
    done

    echo "> Notes: $NOTE" >> "$MD_FILE"
    echo ">" >> "$MD_FILE"
  done
done

cat >> "$MD_FILE" << STRUCTURE

> [!tip] Structure
> **Entry:** $ENTRY
> **Main Action:** $ACTION
> **Exit:** $EXIT
>
> **Lead Cue:** $LEAD_CUE
> **Follow Cue / Response:** $FOLLOW_CUE
> **Hand Positions:** $HANDS
> **Body Direction:** $BODY_DIR
> **Footwork Note:** $FOOTWORK
> **Timing Note:** $TIMING

> [!summary] Memory and Correction
> **Memory Phrase:** $MEMORY_PHRASE
> **Common Mistake:** $MISTAKE
> **Fix:**
>
> **Visual Snapshots:**
> - Start
> - Midpoint
> - End

> [!todo] Practice Notes
> **What felt good:** $GOOD
> **What felt unclear:** $UNCLEAR
> **What to drill next:** $DRILL
> **Social test goal:** $SOCIAL

> [!check] Review Status
> - [ ] not learned
> - [ ] familiar
> - [ ] can do slowly
> - [ ] can do with music
> - [ ] can do socially
> - [ ] needs cleanup
> - [ ] inconsistent
> - [ ] comfortable
STRUCTURE

ok "Note written: $MD_FILE"

# ─── Obsidian CLI integration (optional) ───
if $USE_CLI; then
  if command -v obsidian >/dev/null 2>&1; then
    info "Opening note in Obsidian via CLI..."
    obsidian open "$MOVE_NAME" 2>/dev/null || warn "Could not open via CLI. Note is still saved to vault."
    ok "Opened in Obsidian"
  else
    warn "Obsidian CLI not found. Install via: https://obsidian.md/cli"
    warn "Note has been saved directly to your vault and will appear on next sync."
  fi
fi

# ─── Summary ───
echo ""
echo -e "${GREEN}═══════════════════════════════════════════${NC}"
echo -e "${GREEN} Export complete!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════${NC}"
echo -e " Note:    ${CYAN}$MD_FILE${NC}"
echo -e " Images:  ${CYAN}$ATTACH_DIR/${SAFE_NAME}_*${NC}"
echo -e " Count:   ${YELLOW}$IMAGE_COUNT snapshots${NC}"
echo ""
echo -e " ${YELLOW}Tip:${NC} If using Obsidian CLI v1.12+, run:"
echo -e "   obsidian open \"$MOVE_NAME\""
echo ""
