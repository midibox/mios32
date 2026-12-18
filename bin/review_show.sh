#!/bin/bash
###############################################################################
# review_show.sh: shows the pre-generated review of a MIOS32 application
# (started by "make review", no AI needed)
#
# SYNTAX: bin/review_show.sh <app-dir>
#
# Prints review/README.md and opens review/index.html with the infographics
# in the web browser (macOS: open, Linux: xdg-open, Windows: start).
# Set REVIEW_OPEN=0 to print only.
#
# The review has two parts: the measured part ("make gen_review", cheap, no
# AI) and the AI part in review/ai ("make gen_review_all"). For each part, a
# note says if the application has newer commits than the part.
###############################################################################

set -u

APP_DIR="${1:-.}"
[[ -d "$APP_DIR" ]] || { echo "SYNTAX: $0 <app-dir>"; exit 1; }
APP_DIR="$( cd "$APP_DIR" && pwd )"
REVIEW="$APP_DIR/review"

if [[ ! -f "$REVIEW/README.md" ]]; then
  echo "There is no review of $(basename "$APP_DIR") yet."
  echo "Generate the measured part with: make gen_review (no AI)"
  echo "and the texts and infographics with: make gen_review_all (AI agent)"
  exit 0
fi

# README.md, with images as references
sed -E 's/!\[([^]]*)\]\(([^)]*)\)/[image: \1 - review\/\2]/' "$REVIEW/README.md"
echo

# has the application changed since each part was generated?
behind() {   # <meta file>: prints the number of newer commits of the application
  local c
  c=$(sed -n 's/^commit=//p' "$1" 2>/dev/null)
  [[ -n "$c" && "$c" != "unknown" ]] || return
  git -C "$APP_DIR" rev-parse -q --verify "$c^{commit}" > /dev/null 2>&1 || return
  git -C "$APP_DIR" rev-list --count "$c..HEAD" -- . ':(exclude)review' 2>/dev/null
}
echo "Status now:"
n=$(behind "$REVIEW/data/meta.txt")
if [[ -z "$n" ]]; then
  echo "- measured part (memory, data/): unknown commit - update it with: make gen_review"
elif [[ "$n" == "0" ]]; then
  echo "- measured part (memory, data/): current"
else
  echo "- measured part (memory, data/): $n newer commit(s) - update it with: make gen_review (cheap, no AI)"
fi
if [[ ! -f "$REVIEW/ai/meta.txt" ]]; then
  echo "- AI part (texts, purpose, architecture): not generated yet - make gen_review_all"
else
  n=$(behind "$REVIEW/ai/meta.txt")
  if [[ "$n" == "0" ]]; then
    echo "- AI part (texts, purpose, architecture): current"
  elif [[ -n "$n" ]]; then
    echo "- AI part (texts, purpose, architecture): $n newer commit(s), might be outdated - make gen_review_all (AI agent)"
  else
    echo "- AI part (texts, purpose, architecture): unknown commit - make gen_review_all (AI agent)"
  fi
fi

# infographics in the browser
page="$REVIEW/index.html"
if [[ "${REVIEW_OPEN:-1}" != "0" && -f "$page" ]]; then
  if [[ "$(uname)" == "Darwin" ]]; then
    open "$page" && echo "Opened review/index.html in the web browser."
  elif command -v cygpath > /dev/null 2>&1; then
    cmd.exe /c start "" "$(cygpath -w "$page")" && echo "Opened review/index.html in the web browser."
  elif [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v xdg-open > /dev/null 2>&1; then
    xdg-open "$page" > /dev/null 2>&1 && echo "Opened review/index.html in the web browser."
  else
    echo "Infographics: $page"
  fi
fi
exit 0
