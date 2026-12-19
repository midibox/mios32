# Bootloader Updater - Review

A MIOS32 application that checks the bootloader in flash sector 0 of a core module, installs its built-in bootloader image if it differs, and changes the bootloader settings (fastboot, USB name, device ID, LCD) from the MIOS terminal; for the LPC1768/LPC1769, STM32F103 and STM32F407 core modules.

Measured 2026-12-19, commit `b7c2a429` + uncommitted changes (`make gen_review`) · AI part 2026-12-19, commit `b7c2a429`

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 4s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 3s, 3 of 3 checks ok |
| ✅ passed | `compile/bsl_image` | the bootloader images of the updater are the same as those linked into every MIOS32 application | 0s, 10 of 10 checks ok |
| ✅ passed | `virtual/boot` | virtual prototype (Renode): bootloader check, update of a damaged bootloader, flash content and kept settings after the update, terminal commands, settings stored in flash | 35s, 17 of 17 checks ok |
| ✅ passed | `device/boot` | physical device (MIOS Studio): upload, bootloader check, terminal command | 35s, 9 of 9 checks ok |

5 expected · 5 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building updater                  for MBHP_CORE_STM32F4  ... ok
Building updater                  for MBHP_CORE_LPC17    ... ok
Building updater                  for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
updater                  MBHP_CORE_STM32F4   132.2K/1024.0K   891.8K    16.5K/128.0K   111.5K    0.0K/64.0K       0       0     46/46
updater                  MBHP_CORE_LPC17       67.8K/512.0K   444.2K      2.5K/32.0K    29.5K   10.3K/32.0K       0       0       3/3
updater                  MBHP_CORE_STM32       72.4K/512.0K   439.6K     12.6K/64.0K    51.4K             -       0       0       2/2

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building updater                  for MBHP_CORE_STM32F4  ... ok (26 warnings)
Building updater                  for MBHP_CORE_LPC17    ... ok (3 warnings)
Building updater                  for MBHP_CORE_STM32    ... ok (2 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (26, 0 of them in bootloader/updater)
  ok      MBHP_CORE_LPC17: no new warnings (3, 0 of them in bootloader/updater)
  ok      MBHP_CORE_STM32: no new warnings (2, 0 of them in bootloader/updater)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>compile/bsl_image</code>: passed</summary>

```text
  ok      bsl_image_STM32F4DISCOVERY.inc = mios32/STM32F4xx/mios32_bsl_STM32F4DISCOVERY.inc (16384 bytes, 16 KB expected)
  ok      bsl_image_MBHP_CORE_STM32.inc = mios32/STM32F10x/mios32_bsl_MBHP_CORE_STM32.inc (16384 bytes, 16 KB expected)
  ok      bsl_image_MBHP_CORE_STM32_CL.inc = mios32/STM32F10x/mios32_bsl_MBHP_CORE_STM32_CL.inc (16384 bytes, 16 KB expected)
  ok      bsl_image_LPCXPRESSO_1768.inc = mios32/LPC17xx/mios32_bsl_LPCXPRESSO_1768.inc (16384 bytes, 16 KB expected)
  ok      bsl_image_LPCXPRESSO_1769.inc = mios32/LPC17xx/mios32_bsl_LPCXPRESSO_1769.inc (16384 bytes, 16 KB expected)
  ok      bsl_image_LPCXPRESSO_1768.inc (included by app.c) is compared
  ok      bsl_image_LPCXPRESSO_1769.inc (included by app.c) is compared
  ok      bsl_image_MBHP_CORE_STM32.inc (included by app.c) is compared
  ok      bsl_image_MBHP_CORE_STM32_CL.inc (included by app.c) is compared
  ok      bsl_image_STM32F4DISCOVERY.inc (included by app.c) is compared
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
Run 1 (bootloader up-to-date), terminal:
  | 
  | ====================
  | Bootloader 1.018
  | ====================
  | 
  | Checking Bootloader...
  | No mismatches found.
  | The bootloader is up-to-date!
  | You can upload another application now!
  | Or type 'help' in MIOS Terminal for additional options!
  | Welcome to Bootloader 1.018!
  | Following commands are available:
  |   set fastboot <1 or 0>:   if 1, the initial bootloader wait phase will be skipped (current: 1)
  |   set single_usb <1 or 0>: if 1, USB will only be initialized for a single port (current: 0)
  |   set spi_midi <1 or 0>:   if 1, SPI MIDI interface will be enabled (current: 0)
  |   set enforce_usb_device <1 or 0>: if 1, USB device mode will be enforced (current: 0)
  |   set device_id <value>:   sets MIOS32 Device ID to given value (current: 0 resp. 0x00)
  |   set usb_name <name>:     sets USB device name (current: '')
  |   set lcd_type <value>:    sets LCD type ID (current: 0x00 - CLCD)
  |   set lcd_num_x <value>:   sets number of LCD devices (X direction, current: 2)
  |   set lcd_num_y <value>:   sets number of LCD devices (Y direction, current: 1)
  |   set lcd_width <value>:   sets width of a single LCD (current: 16)
  |   set lcd_height <value>:  sets height of a single LCD (current: 2)
  |   lcd_types:               lists all known LCD types
  |   testlcdpin:     type this command to get further informations about this testmode.
  |   store:                   stores the changed settings in flash (and updates all LCDs)
  |   restore:                 restores previous settings from flash
  |   reset:                   resets the MIDIbox (!)
  |   help:                    this page
  ok      boot message 'Bootloader 1.018' at the terminal
  ok      'Checking Bootloader...'
  ok      'No mismatches found.' and 'The bootloader is up-to-date!'
  ok      no update started
  ok      flash sector 0 is the bootloader image (16384 bytes read)
  ok      terminal: 'help' answers with 'Welcome to Bootloader 1.018!'
  ok      terminal: the help page lists the commands, from 'set fastboot' to 'help'
Run 2 (damaged bootloader), terminal:
  | 
  | ====================
  | Bootloader 1.018
  | ====================
  | 
  | Checking Bootloader...
  | Mismatch at address 0x3a00
  | Bootloader requires an update...
  | Starting Update - don't power off!!!
  | Checking Bootloader...
  | The bootloader has been successfully updated!
  | You can upload another application now!
  | Or type 'help' in MIOS Terminal for additional options!
  | Customized USB device name changed to 'MIOS32 CI' after 'store'.
  | Enter 'store' to permanently save this setting in flash!
  | New settings stored.
  | Initialize LCD #1
  | Initialize LCD #2
  ok      'Mismatch at address 0x3a00'
  ok      'Bootloader requires an update...' and 'Starting Update - don't power off!!!'
  ok      'The bootloader has been successfully updated!'
  ok      no retries or errors
  ok      flash sector 0 is the bootloader image again (byte 0x3a00: 0xff)
  ok      info range kept: fastboot (0x3fd2: 0x42 0x01, expected 0x42 0x01)
  ok      info range kept: USB device name 'TEST' (expected 'TEST')
  ok      terminal: 'set usb_name MIOS32 CI' and 'store' answer 'New settings stored.'
  ok      store: USB device name 'MIOS32 CI' in flash (expected 'MIOS32 CI')
  ok      store: the bootloader code is unchanged
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIDIbox SEQ V4+' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (Bootloader 1.018)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
Terminal output after the start (12 lines):
  | Initialize LCD #1
  | Initialize LCD #2
  | 
  | ====================
  | Bootloader 1.018
  | ====================
  | 
  | Checking Bootloader...
  | No mismatches found.
  | The bootloader is up-to-date!
  | You can upload another application now!
  | Or type 'help' in MIOS Terminal for additional options!
  ok      the updater checked the bootloader: up-to-date
  ok      no error messages (retry, failed)
  ok      query after the upload: the core runs 'Bootloader 1.018'
Terminal output of 'help' (19 lines):
  | Welcome to Bootloader 1.018!
  | Following commands are available:
  |   set fastboot <1 or 0>:   if 1, the initial bootloader wait phase will be skipped (current: 1)
  |   set single_usb <1 or 0>: if 1, USB will only be initialized for a single port (current: 0)
  |   set spi_midi <1 or 0>:   if 1, SPI MIDI interface will be enabled (current: 0)
  |   set enforce_usb_device <1 or 0>: if 1, USB device mode will be enforced (current: 0)
  |   set device_id <value>:   sets MIOS32 Device ID to given value (current: 0 resp. 0x00)
  |   set usb_name <name>:     sets USB device name (current: '')
  |   set lcd_type <value>:    sets LCD type ID (current: 0x00 - CLCD)
  |   set lcd_num_x <value>:   sets number of LCD devices (X direction, current: 2)
  |   set lcd_num_y <value>:   sets number of LCD devices (Y direction, current: 1)
  |   set lcd_width <value>:   sets width of a single LCD (current: 16)
  |   set lcd_height <value>:  sets height of a single LCD (current: 2)
  |   lcd_types:               lists all known LCD types
  |   testlcdpin:     type this command to get further informations about this testmode.
  |   store:                   stores the changed settings in flash (and updates all LCDs)
  |   restore:                 restores previous settings from flash
  |   reset:                   resets the MIDIbox (!)
  |   help:                    this page
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to Bootloader 1.018!'
  ok      help: the commands are listed, from 'set fastboot' to 'help'
Note: the MIDIbox runs the bootloader updater now; upload the application again.
```

</details>

## Findings

- ℹ️ Compiler warnings: STM32F407 46, LPC1769 3, STM32F103 2.

![Memory consumption](memory.svg)

From the code review (AI, commit `b7c2a429`):

- The updater erases and programs flash sector 0 without asking, at every start with a different bootloader and at every `store` of a setting (`UpdateBSL()` in `app.c` rewrites the whole sector); a power loss meanwhile leaves the core without bootloader, which only JTAG/SWD or the chip's serial bootloader can repair.
- `bsl_image_*.inc` must stay byte-identical to `mios32/<family>/mios32_bsl_*.inc`, the bootloader every application links into sector 0 (test `compile/bsl_image`); a new bootloader version needs both regenerated with `bootloader/src/gen_inc_file.pl`, and the version in `mios32_config.h` and `README.md`.
- The virtual test runs the check, the update and `store` on the STM32F407 only: the page erase of the STM32F103 and the IAP calls of the LPC17 are not tested without hardware.
- The device test can rewrite the bootloader of the connected MIDIbox and leaves the updater running there, so it is started on purpose only. For this review it ran on an MBHP_CORE_STM32F4 (bootloader up-to-date, 9 of 9 checks), and the application was uploaded again afterwards.
- Memory isn't a concern: no own tasks, small RAM use; flash holds the bootloader twice (sector 0 and the image), which is intended.
- Unclear status LED: `APP_Background()` switches it on as the sign that the core may be powered off (README: "permanently on"), but `APP_Tick()` toggles it every millisecond; check on hardware before relying on the LED.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Check**: `APP_Background()` (`app.c`) prints the version and calls `CompareBSL()`, which compares sector 0 with `bsl_image` byte by byte, without the info range.
- **Update**: `UpdateBSL()` (`app.c`) with IRQs disabled: STM32F407 erases sector 0, STM32F103 erases 1 or 2 KB pages (`FLASH_*` of the ST library); LPC17 programs 256-byte blocks via IAP (`iap_entry()`); then compares again, up to 5 tries.
- **Images**: `bsl_image_<board>.inc` (5 variants: STM32F4DISCOVERY for MBHP_CORE_STM32F4, MBHP_CORE_STM32 with `_CL`, LPCXPRESSO_1768/1769), selected by `MIOS32_BOARD_*` and `MIOS32_PROCESSOR_*`.
- **Settings**: the info range (last 256 bytes of sector 0, addresses in `include/mios32/mios32_sys.h`): fastboot, single USB, SPI MIDI, enforced USB device, device ID, USB name, LCD parameters; read by `RetrieveBootInfos()`, written by `UpdateBSL()`.
- **Terminal**: `TERMINAL_Parse()`/`TERMINAL_ParseLine()` (`app.c`): `set ...`, `store`, `restore`, `lcd_types`, `reset`, `help`; LCD commands of `modules/app_lcd/universal`.
- **Output**: messages to MIDI OUT1 (UART0) and USB0 (`DEBUG_MSG`), status on all LCDs (`LCD_Update()`), the status LED flickers while the flash is written.
- **Configuration**: `mios32_config.h` (boot message = version "Bootloader 1.018"), traditional programming model, universal LCD driver.

| Task | Priority | Job |
|---|---|---|
| idle hook | idle | `APP_Background()`: check and update, then waits forever |
| `TASK_MIDI_Hooks` | MIOS32 | MIDI IN, SysEx, terminal commands |
| `TASK_Hooks` | MIOS32 | `APP_Tick()`: toggles the status LED every ms |
