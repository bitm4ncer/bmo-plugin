#!/usr/bin/env bash
# BMO greeting banner — self-contained, uses this plugin's own assets.
# Works as a Claude Code SessionStart hook (CLAUDE_PLUGIN_ROOT is set) and
# standalone (falls back to this script's own directory).

set -euo pipefail

# --- Locate plugin assets -----------------------------------------------------
FF_DIR="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/fastfetch"
[ -d "$FF_DIR" ] || FF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

EYES_FILE="$FF_DIR/bmo_eyes.txt"
MOUTHS_FILE="$FF_DIR/bmo_mouths.txt"
SAYINGS_FILE="$FF_DIR/bmo_sayings.txt"

# --- Randomize BMO's face -----------------------------------------------------
EYES=$(shuf -n 1 "$EYES_FILE")
MOUTH=$(shuf -n 1 "$MOUTHS_FILE")

# --- Compact mode: one-line face + saying, no logo (for narrow windows) --------
if [ "${1:-}" = "--compact" ]; then
  LEYE=$(printf '%s' "$EYES" | awk '{print $1}')
  REYE=$(printf '%s' "$EYES" | awk '{print $NF}')
  MOUTH_T=$(printf '%s' "$MOUTH" | tr -d ' ')
  SAYING=$(shuf -n 1 "$SAYINGS_FILE")
  printf '\x1b[1;36m[%s %s %s]\x1b[0m \x1b[1;32m%s\x1b[0m\n' "$LEYE" "$MOUTH_T" "$REYE" "$SAYING" >&2
  exit 0
fi

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
ASCII_FILE="$TMP_DIR/ascii.txt"

cat > "$ASCII_FILE" << EOF
\$3      \|/
    ——(@)——
      /|\   \$1
        ˏ__________
       /| \$6________ \$1|
       ||\$6|  ${EYES} |\$1|
       ||\$6|   ${MOUTH}   |\$1|
       ;| \$6¯¯¯¯¯¯¯¯ \$1|__/
      /|| \$6==\$2  ^ \$5 o \$1|
     / || \$3 +\$1  \$4 O  \$1 |
       |/¯¯¯¯¯¯¯¯¯¯/
       ´¯¯|¯¯¯¯|¯¯´
 \$6 ________\$1L\$6____\$1L\$6_______
 \$6 _________ _____ ______
 \$6 __________ ______ _____
 \$6 ___________  ______  ___
 \$6 ________

EOF

# --- Full experience if fastfetch is available --------------------------------
if command -v fastfetch >/dev/null 2>&1; then
  CFG="$TMP_DIR/config.jsonc"
  cat > "$CFG" << EOF
{
  "logo": {
    "type": "file",
    "source": "$ASCII_FILE",
    "padding": { "top": 1, "right": 4 },
    "color": { "1": "green", "2": "cyan", "3": "yellow", "4": "red", "5": "blue", "6": "white" }
  },
  "display": { "separator": " " },
  "modules": [
    { "type": "command", "text": "bash '$FF_DIR/color_wave.sh'", "key": " " },
    { "type": "command", "text": "shuf -n 1 '$SAYINGS_FILE'", "key": " ", "keyColor": "green" },
    { "type": "command", "text": "bash '$FF_DIR/color_wave.sh'", "key": " " },
    { "type": "break" },
    { "type": "title", "keyWidth": 10, "keyColor": "cyan" },
    { "type": "os", "key": "├─ SYS", "keyColor": "bold_red" },
    { "type": "kernel", "key": "├─ KRN", "keyColor": "bold_yellow" },
    { "type": "uptime", "key": "├─ UPT", "keyColor": "bold_green" },
    { "type": "shell", "key": "├─ SHL", "keyColor": "1;38;5;51" },
    { "type": "cpu", "key": "├─ CPU", "keyColor": "bold_blue" },
    { "type": "memory", "key": "└─ MEM", "keyColor": "1;38;2;98;24;191" },
    { "type": "break" },
    { "type": "colors", "symbol": "circle", "paddingLeft": 2, "block": ["0-9"] }
  ]
}
EOF
  fastfetch --config "$CFG" >&2
  exit 0
fi

# --- Fallback: no fastfetch — print the face + saying with colors -------------
SAYING=$(shuf -n 1 "$SAYINGS_FILE")
# Expand the $1..$6 color slots to ANSI so the ascii still looks right.
sed -e 's/\$1/\x1b[32m/g' -e 's/\$2/\x1b[36m/g' -e 's/\$3/\x1b[33m/g' \
    -e 's/\$4/\x1b[31m/g' -e 's/\$5/\x1b[34m/g' -e 's/\$6/\x1b[37m/g' \
    "$ASCII_FILE" >&2
printf '\x1b[0m' >&2
printf '\x1b[1;32m  %s\x1b[0m\n' "$SAYING" >&2
