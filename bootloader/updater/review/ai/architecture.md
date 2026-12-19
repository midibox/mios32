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
