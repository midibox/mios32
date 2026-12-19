#!/bin/bash
# The bootloader images of the updater (bsl_image_*.inc, written into flash
# sector 0 by the updater) must be the same as the images that every MIOS32
# application links into flash sector 0 (mios32/<family>/mios32_bsl_*.inc,
# section .mios32_bsl). Both are generated from the bootloader binaries by
# bootloader/src/gen_inc_file.pl. If only one of them is updated, the updater
# installs another bootloader than the applications carry.
# Compares the bytes of the arrays, not the text (comments, names differ).
# Started by "make test", see $MIOS32_PATH/bin/ci_run_tests.sh
fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
bytes() { # <inc file>: the bytes of the array, one per line
  grep -o '0x[0-9a-fA-F][0-9a-fA-F]' "$1" | tr 'A-F' 'a-f'
}

pairs="STM32F4DISCOVERY:STM32F4xx/mios32_bsl_STM32F4DISCOVERY.inc
MBHP_CORE_STM32:STM32F10x/mios32_bsl_MBHP_CORE_STM32.inc
MBHP_CORE_STM32_CL:STM32F10x/mios32_bsl_MBHP_CORE_STM32_CL.inc
LPCXPRESSO_1768:LPC17xx/mios32_bsl_LPCXPRESSO_1768.inc
LPCXPRESSO_1769:LPC17xx/mios32_bsl_LPCXPRESSO_1769.inc"

for p in $pairs; do
  upd="$APP_DIR/bsl_image_${p%%:*}.inc"
  lib="$MIOS32_PATH/mios32/${p#*:}"
  if [[ ! -f "$upd" || ! -f "$lib" ]]; then
    check "bsl_image_${p%%:*}.inc and mios32/${p#*:} exist" 0
    continue
  fi
  n=$(bytes "$upd" | wc -l | tr -d ' ')
  same=$(cmp -s <(bytes "$upd") <(bytes "$lib") && echo 1 || echo 0)
  check "bsl_image_${p%%:*}.inc = mios32/${p#*:} ($n bytes, 16 KB expected)" $(( same && n == 16384 ))
done

# every image the updater includes (app.c) is covered above
for inc in $(grep -o 'bsl_image_[A-Za-z0-9_]*\.inc' "$APP_DIR/app.c" | sort -u); do
  check "$inc (included by app.c) is compared" $([[ "$pairs" == *"${inc#bsl_image_}"* || "$pairs" == *"${inc%.inc}"* ]] && echo 1 || echo 0)
done
exit $fail
