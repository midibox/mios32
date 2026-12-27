#!/bin/bash
################################################################################
# MIOS Studio: release packages for Linux, macOS and Windows
#
#   releases/release.sh [options]        (or: make packages ARGS="<options>")
#
# Starts the GitHub workflow mios_studio_build.yml for master, waits for it,
# downloads and checks the three packages and copies them to the download
# folder of the website:
#   MIOS_Studio_<version>.app.zip   macOS
#   MIOS_Studio_<version>.zip       Windows
#   MIOS_Studio_<version>.tar.gz    Linux
# Nothing is copied unless all three packages are ok. Existing packages are
# only overwritten with --overwrite. The version is taken from src/version.h of the built commit.
#
#   --run <id>     use the packages of this finished workflow run
#   --rev <rN>     release the same version again: MIOS_Studio_<version>_<rN>...
#   --overwrite    replace the packages of this version
#   --dest <dir>   other download folder (default: ~/Sites/ucapps/mios_studio)
#   --dry-run      only check, don't copy; also allows runs of other branches
#
# Needs macOS and the GitHub CLI (gh auth login). The links on the website
# are not changed.
################################################################################

WORKFLOW=mios_studio_build.yml
REPO=midibox/mios32
DEST=~/Sites/ucapps/mios_studio
RUN=""
REV=""
DRY_RUN=0
OVERWRITE=0

die() { echo "ERROR: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --run|--rev|--dest)
      [ -n "$2" ] || die "$1 needs a value"
      case "$1" in --run) RUN=$2 ;; --rev) REV=$2 ;; --dest) DEST=$2 ;; esac
      shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --overwrite) OVERWRITE=1; shift ;;
    -h|--help) sed -n '3,/^####/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option $1 (see --help)" ;;
  esac
done

[ "$(uname -s)" = "Darwin" ] || die "this script needs macOS (lipo, codesign)"
[ -z "$REV" ] || [[ "$REV" =~ ^r[0-9]+$ ]] || die "--rev must be r2, r3, ..."
[ -d "$DEST" ] || die "folder $DEST not found"
command -v gh >/dev/null || die "GitHub CLI (gh) not found"

# <commit>: version in src/version.h, e.g. 2.4.10
get_version()
{
  gh api -H "Accept: application/vnd.github.raw" \
    "repos/$REPO/contents/tools/mios_studio/src/version.h?ref=$1" |
    sed -n 's/.*MIOS_STUDIO_VERSION "\([0-9.]*\)".*/\1/p'
}

# sets VERSION, NAME (package in the workflow) and TARGET (released package)
# and stops if this version has already been released
check_version()
{
  VERSION=$(get_version "$1")
  [ -n "$VERSION" ] || die "can't read the version of $1"
  NAME=MIOS_Studio_${VERSION//./_}
  TARGET=$NAME${REV:+_$REV}
  for ext in app.zip zip tar.gz; do
    if [ -e "$DEST/$TARGET.$ext" ]; then
      [ $DRY_RUN = 1 ] || [ $OVERWRITE = 1 ] || die "$DEST/$TARGET.$ext already exists - increment the version, or use --rev or --overwrite"
      echo "Note: $DEST/$TARGET.$ext already exists"
    fi
  done
}

if [ -z "$RUN" ]; then
  # before the build: don't wait for a version which can't be released
  SHA=$(gh api "repos/$REPO/commits/master" --jq .sha) || die "can't read master from GitHub"
  check_version "$SHA"
  last=$(gh run list -R $REPO --workflow=$WORKFLOW --event=workflow_dispatch --limit 1 --json databaseId --jq '.[0].databaseId // 0') || die "can't list the workflow runs"
  echo "Starting the build of MIOS Studio $VERSION (master, ${SHA:0:8})"
  gh workflow run $WORKFLOW -R $REPO --ref master || die "can't start the workflow"
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    sleep 5
    RUN=$(gh run list -R $REPO --workflow=$WORKFLOW --event=workflow_dispatch --commit "$SHA" --limit 5 --json databaseId --jq "[.[].databaseId | select(. > $last)] | min // empty")
    [ -n "$RUN" ] && break
  done
  [ -n "$RUN" ] || die "the started run wasn't found, see: gh run list --workflow=$WORKFLOW"
  echo "Waiting for https://github.com/$REPO/actions/runs/$RUN"
  gh run watch "$RUN" -R $REPO --interval 15 >/dev/null
fi

INFO=$(gh run view "$RUN" -R $REPO --json conclusion,headBranch,headSha,workflowName \
       --jq '[.headSha, .headBranch, (if .conclusion == "" then "unfinished" else .conclusion end), .workflowName] | join("|")') || die "run $RUN not found"
IFS='|' read -r SHA BRANCH CONCLUSION WORKFLOW_NAME <<< "$INFO"
[ "$WORKFLOW_NAME" = "MIOS Studio build" ] || die "run $RUN is a run of '$WORKFLOW_NAME'"
[ "$CONCLUSION" = "success" ] || die "run $RUN: $CONCLUSION, see: gh run view $RUN --log-failed"
[ "$BRANCH" = "master" ] || [ $DRY_RUN = 1 ] || die "run $RUN was built from $BRANCH, not from master"
check_version "$SHA"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/mios_studio_release.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/mac" "$TMP/win" "$TMP/linux"

gh run download "$RUN" -R $REPO -D "$TMP/download" || die "download failed"
MAC=$TMP/download/MIOS_Studio_macOS/$NAME.app.zip
WIN=$TMP/download/MIOS_Studio_Windows/$NAME.zip
LINUX=$TMP/download/MIOS_Studio_Linux/$NAME.tar.gz

# macOS: universal app, intact signature, correct version
ditto -x -k "$MAC" "$TMP/mac" || die "$MAC missing or damaged"
APP=$TMP/mac/MIOS_Studio.app
# (not lipo -verify_arch: some lipo versions accept only one architecture)
ARCHS=" $(lipo -archs "$APP/Contents/MacOS/MIOS_Studio") "
[[ "$ARCHS" == *" x86_64 "* && "$ARCHS" == *" arm64 "* ]] || die "macOS: not a universal binary:$ARCHS"
codesign --verify --strict "$APP" || die "macOS: signature damaged"
[ "$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")" = "$VERSION" ] || die "macOS: wrong version"

# <binary> <expected file type> <platform>
check_binary()
{
  file -b "$1" | grep -q "$2" || die "$3: wrong file type: $(file -b "$1")"
  LC_ALL=C grep -aqF "$VERSION" "$1" || die "$3: version $VERSION not found in the binary"
}
unzip -q "$WIN" -d "$TMP/win" || die "$WIN missing or damaged"
check_binary "$TMP/win/MIOS_Studio.exe" "PE32+ .*x86-64" Windows
tar -xzf "$LINUX" -C "$TMP/linux" || die "$LINUX missing or damaged"
[ -x "$TMP/linux/MIOS_Studio" ] || die "Linux: MIOS_Studio isn't executable"
check_binary "$TMP/linux/MIOS_Studio" "ELF 64-bit.*x86-64" Linux
[ -x "$TMP/linux/install_desktop.sh" ] && [ -f "$TMP/linux/mios_studio.png" ] || die "Linux: install_desktop.sh or mios_studio.png missing"

echo "Packages of run $RUN ($BRANCH, ${SHA:0:8}) are ok"
if [ $DRY_RUN = 1 ]; then
  echo "Dry run, would copy to $DEST:"
  printf '  %s\n' "$TARGET.app.zip" "$TARGET.zip" "$TARGET.tar.gz"
  exit 0
fi

[ $OVERWRITE = 1 ] && CP="cp -f" || CP="cp -n"
$CP "$MAC"   "$DEST/$TARGET.app.zip" &&
$CP "$WIN"   "$DEST/$TARGET.zip" &&
$CP "$LINUX" "$DEST/$TARGET.tar.gz" || die "copying to $DEST failed"
ls -l "$DEST/$TARGET".{app.zip,zip,tar.gz}
echo "The links in $(dirname "$DEST")/mios_studio.html have to be updated by hand"
