#!/bin/bash
###############################################################################
# vscode_intellisense.sh: writes compile_commands.json into the repository
# root, so that the C/C++ extension of VS Code (IntelliSense, see
# .vscode/c_cpp_properties.json), clangd or other editors know the include
# paths and defines of each source file, exactly as the build uses them.
#
# SYNTAX: bin/vscode_intellisense.sh [--core <core>] [<app-dir> ...]
#
#   --core <core>  the core whose flags are used (source_me_<core>),
#                  default MBHP_CORE_STM32F4
#   <app-dir>      the applications to include, default all applications
#                  (apps/ and bootloader/updater) with a Makefile that
#                  includes include/makefile/common.mk
#
# The flags come from "make -s print_compile_info" (include/makefile/common.mk)
# of each application: nothing is built. A source file that several
# applications share (e.g. ../midibox_seq_v4/core/*.c in MIDIbox SEQ V4 Lite)
# gets the flags of the application in whose folder it is. Files outside of
# the applications (mios32/, modules/, ...) get the flags of the first
# application that uses them: apps/templates/app_skeleton, then the
# applications with ci/ tests (e.g. MIDIbox SEQ V4), then the others in
# alphabetical order. Run it again after a change of a Makefile or of the core.
# compile_commands.json contains absolute paths of this machine and isn't
# part of the repository (.gitignore).
###############################################################################

MIOS32_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE=MBHP_CORE_STM32F4
APPS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --core) CORE="$2"; shift ;;
    -h|--help) sed -n "3,25p" "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) APPS+=( "$1" ) ;;
  esac
  shift
done

[[ -f "$MIOS32_PATH/source_me_$CORE" ]] || { echo "ERROR: unknown core $CORE (no source_me_$CORE)"; exit 1; }
source "$MIOS32_PATH/source_me_$CORE"
# VS Code started from the Dock may have a PATH without the toolchain
for d in /opt/mios32/bin "$HOME/arm-toolchain/bin" /usr/local/bin /opt/homebrew/bin; do
  command -v "$MIOS32_GCC_PREFIX-gcc" > /dev/null && break
  [[ -x "$d/$MIOS32_GCC_PREFIX-gcc" ]] && PATH="$PATH:$d"
done
cc=$(command -v "$MIOS32_GCC_PREFIX-gcc") || { echo "ERROR: $MIOS32_GCC_PREFIX-gcc not found in PATH"; exit 1; }
cpp=$(command -v "$MIOS32_GCC_PREFIX-g++") || cpp="$cc"

if [[ ${#APPS[@]} -eq 0 ]]; then
  # order for shared files (mios32/, modules/, ...): the template first, then
  # the maintained applications (with ci/ tests), then the others
  while IFS= read -r app; do
    APPS+=( "$app" )
  done < <(cd "$MIOS32_PATH" && grep -rl --include=Makefile 'include/makefile/common.mk' apps bootloader |
             sed 's,/Makefile$,,' | sort |
             awk '{ p = ($0 == "apps/templates/app_skeleton") ? 0 : (system("test -d \"" $0 "/ci\"") == 0 ? 1 : 2); print p "\t" $0 }' |
             sort -s -k1,1n | cut -f2)
fi

out="$MIOS32_PATH/compile_commands.json"
tmp=$(mktemp "${TMPDIR:-/tmp}/compile_commands.XXXXXX")
# own file per run in the same directory (atomic mv): VS Code may run this
# task in several windows at once (runOn folderOpen), the last one wins
new=$(mktemp "$out.XXXXXX") && chmod 644 "$new"
ok=0; failed=()
for app in "${APPS[@]}"; do
  dir="$(cd "$MIOS32_PATH" && cd "$app" 2>/dev/null && pwd)" || { failed+=( "$app" ); continue; }
  info=$(cd "$dir" && make -s print_compile_info 2>/dev/null) || { failed+=( "$app" ); continue; }
  [[ "$info" == *C_SOURCE=* ]] || { failed+=( "$app" ); continue; }
  printf 'DIR=%s\n%s\n' "$dir" "$info" >> "$tmp"
  ok=$(( ok + 1 ))
done

# one JSON entry per source file; the flags stay as the shell would see them
# ("command"), e.g. -DMIOS32_BOARD_STR=\"MBHP_CORE_STM32F4\"
CC_ABS="$cc" CPP_ABS="$cpp" perl -e '
  use strict; use warnings; use File::Spec;
  my (%entry, @order, %app_of, $dir, %v);
  sub esc { my $s = shift; $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g; $s }
  sub flush {
    return unless defined $dir;
    for my $k (qw(C CPP)) {
      for my $f (split " ", $v{"${k}_SOURCE"} // "") {
        my $file = File::Spec->rel2abs($f, $dir);
        1 while $file =~ s{/[^/]+/\.\./}{/};        # a/b/../c -> a/c
        my $own = index($file, "$dir/") == 0;
        next if exists $entry{$file} && !($own && !$app_of{$file});
        push @order, $file unless exists $entry{$file};
        $app_of{$file} = $own;
        my $cmd = ($k eq "C" ? $ENV{CC_ABS} : $ENV{CPP_ABS}) . " " .
                  ($k eq "C" ? $v{CFLAGS} : $v{CPPFLAGS}) . " -c $file";
        $entry{$file} = sprintf(qq(  {\n    "directory": "%s",\n    "file": "%s",\n    "command": "%s"\n  }),
                                esc($dir), esc($file), esc($cmd));
      }
    }
  }
  while (<>) {
    chomp;
    if (/^DIR=(.*)/) { flush(); $dir = $1; %v = (); next }
    $v{$1} = $2 if /^(\w+)=(.*)$/;
  }
  flush();
  print "[\n", join(",\n", map { $entry{$_} } @order), "\n]\n";
' "$tmp" > "$new" && mv "$new" "$out"
rc=$?
rm -f "$tmp" "$new"
[[ $rc -eq 0 ]] || { echo "ERROR: compile_commands.json not written"; exit 1; }

echo "compile_commands.json: $(grep -c '"file"' "$out") source files of $ok applications ($CORE)"
if [[ ${#failed[@]} -gt 0 ]]; then
  echo "skipped (make print_compile_info failed): ${failed[*]}"
fi
exit 0
