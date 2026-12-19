---
applyTo: "bootloader/updater/**"
description: "Bootloader updater: bootloader check and update in flash sector 0, settings of the info range, images, tests"
---

# Bootloader updater knowledge

Application-specific facts. General MIOS32 facts are in `mios32.instructions.md`.

## What it does

- `bootloader/updater` is a normal MIOS32 application (single `app.c`,
  traditional programming model, no own tasks). At its start
  (`APP_Background()`) it compares flash sector 0 (16 KB,
  `0x08000000..0x08003fff` on STM32/STM32F4, `0x0..0x3fff` on LPC17) with
  its built-in image (`bsl_image_<board>.inc`, selected in `app.c` by
  `MIOS32_BOARD_*`/`MIOS32_PROCESSOR_*`). The info range
  (`MIOS32_SYS_ADDR_BSL_INFO_BEGIN..END`, last 256 bytes of the sector, see
  `include/mios32/mios32_sys.h`) isn't compared.
- On a mismatch it programs the image without asking (`UpdateBSL()`: STM32F4
  erases sector 0 once and programs half-words with IRQs disabled; STM32F1
  erases per page; LPC17 uses IAP per 256-byte block), compares again and
  retries up to 5 times. The settings of the info range are read before
  (`RetrieveBootInfos()`) and written again.
- Terminal commands (`TERMINAL_ParseLine()`): `set fastboot|single_usb|
  spi_midi|enforce_usb_device|device_id|usb_name|lcd_*`, `lcd_types`,
  `store` (writes the settings: runs `UpdateBSL()`, i.e. erases and
  programs the whole sector 0 again), `restore`, `reset`, `help`. A `set`
  takes effect only after `store`.
- Messages go to UART0 (MIDI OUT1) and USB0 (`DEBUG_MSG` macros of `app.c`),
  independent of the debug port; terminal answers go to the port of the
  command.
- Danger: a power loss while sector 0 is erased/programmed (update or
  `store`) leaves a core without bootloader; then only JTAG/SWD or the
  chip's serial bootloader helps (README.md).

## Images

- `bsl_image_*.inc` must have the same bytes as
  `mios32/<family>/mios32_bsl_*.inc`, which every MIOS32 application links
  into sector 0 (section `.mios32_bsl`). Both are generated from the
  bootloader binary of `bootloader/src` by `bootloader/src/gen_inc_file.pl`.
  The test `ci/tests/compile/bsl_image.sh` compares them (all 5 images,
  unchanged since 2014, V1.018).
- Version: `MIOS32_LCD_BOOT_MSG_LINE1` in `mios32_config.h`
  ("Bootloader 1.019", 16 chars) and README.md (title, messages, version
  history).
- A release is more than the image: the updater links the current MIOS32
  (LCD driver, type names of `MIOS32_LCD_LcdTypeName()`). V1.018 (2014)
  didn't know the LCD type `CLCD_PP` (added 2015-01), so OLED users couldn't
  select it; V1.019 (2026-12) is a rebuild with the same image. After
  changes in `mios32_lcd`/`app_lcd/universal` or the info range, release a
  new version (`./release.sh release/mios32_bootloader_v1_0xx`).

## Tests

- `make test`: memcheck, static check, `bsl_image` (cores STM32F4, LPC17;
  `make test-all` also STM32).
- `make test-virtual`: in Renode the linked bootloader is already the image,
  so run 1 checks "up-to-date". Run 2 damages byte `0x08003a00` (unused
  padding 0xff, the image ends at 0x3937) before the start: the update runs
  with Renode's STM32F4 flash controller (erase and program work), the
  info range (fastboot, USB name) is kept, `store` writes a new USB name.
- `make test-device`: uploads the updater (board check only). It may write
  the bootloader of the device. The result ("up-to-date" / "successfully
  updated") is printed right after the start: `device_upload ... --wait=15`
  lets MIOS Studio log it. Afterwards the device runs the updater; the
  application must be uploaded again. Ask the user before running it on a
  device.
- The application isn't under `apps/`: the tools (`ci_run_tests.sh`,
  `ci_memcheck.sh`, `review_gen.sh`, `vscode_intellisense.sh`, the GitHub
  workflow) include `bootloader/updater` explicitly or take any folder.
