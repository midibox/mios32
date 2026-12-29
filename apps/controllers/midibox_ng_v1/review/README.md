# MIDIbox NG - Review

A MIDI controller of the MIDIbox platform that is configured with text files on an SD card instead of programming: buttons, encoders, pots, faders, keyboards, LEDs, displays and CV outputs are linked with MIDI and OSC events; it runs on the STM32F407, LPC1769 and STM32F103 core modules.

Measured 2026-12-29, commit `1ca31e90` + uncommitted changes (`make gen_review`) · AI part 2026-12-29, commit `1ca31e90`

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 9s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline | 6s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | boots with an empty SD card: default files, terminal, button, LED, MIDI IN and OUT | 15s, 10 of 10 checks ok |
| ✅ passed | `virtual/patch` | loads a patch with labels and script: encoder, buttons, LEDs, LCD, script | 12s, 10 of 10 checks ok |
| ✅ passed | `virtual/locks` | terminal command while the SD card is loaded: no deadlock (NG-TODO-1) | 12s, 4 of 4 checks ok |
| ✅ passed | `virtual/locks_lcd` | terminal command while a script updates the LCD: no deadlock (NG-TODO-3) | 34s, 3 of 3 checks ok |
| ✅ passed | `virtual/locks_snapshot` | terminal command while the menu stores a snapshot: waits for the SD card (NG-TODO-4) | 15s, 4 of 4 checks ok |
| ✅ passed | `device/boot` | upload to a MIDIbox, boot message, terminal help and sdcard | 26s, 9 of 9 checks ok |

8 expected · 8 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_ng_v1            for MBHP_CORE_STM32F4  ... ok
Building midibox_ng_v1            for MBHP_CORE_LPC17    ... ok
Building midibox_ng_v1            for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_ng_v1            MBHP_CORE_STM32F4   333.0K/1024.0K   691.0K   112.2K/128.0K    15.8K   12.0K/64.0K       0       0     60/60
midibox_ng_v1            MBHP_CORE_LPC17      260.5K/512.0K   251.5K     31.9K/32.0K     0.1K   30.9K/32.0K       0       0     23/23
midibox_ng_v1            MBHP_CORE_STM32      270.3K/512.0K   241.7K     62.3K/64.0K     1.7K             -       0       0     21/21

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_ng_v1            MBHP_CORE_STM32F4  TASK_Hooks                 2584   2400  107%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MBNG_DIN_NotifyToggle>MBNG_EVENT_NotifySendValue>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32F4  TASK_MIDI_Hooks            2728   2400  113%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>MBNG_MF_MIDI_NotifyPackage>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32F4  UIP_TASK_Handler           1020   2400   42%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_ng_v1            MBHP_CORE_STM32F4  prvIdleTask                2552   2400  106%  vApplicationIdleHook>APP_Background>MBNG_FILE_R_CheckRequest>MBNG_FILE_R_Read>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_LPC17    TASK_Hooks                 2172   2048  106%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MBNG_DIN_NotifyToggle>MBNG_EVENT_NotifySendValue>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_LPC17    TASK_MIDI_Hooks            2316   2048  113%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>MBNG_MF_MIDI_NotifyPackage>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_LPC17    UIP_TASK_Handler            968   2048   47%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendDebugStringBody>...
midibox_ng_v1            MBHP_CORE_LPC17    prvIdleTask                2544   2048  124%  vApplicationIdleHook>APP_Background>MBNG_FILE_R_CheckRequest>MBNG_FILE_R_Read>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_STM32    TASK_Hooks                 2172   2400   90%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MBNG_DIN_NotifyToggle>MBNG_EVENT_NotifySendValue>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32    TASK_MIDI_Hooks            2308   2400   96%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>MBNG_MF_MIDI_NotifyPackage>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32    UIP_TASK_Handler           1020   2400   42%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_ng_v1            MBHP_CORE_STM32    prvIdleTask                2544   2400  106%  vApplicationIdleHook>APP_Background>MBNG_FILE_R_CheckRequest>MBNG_FILE_R_Read>...  (accepted worst case)

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midibox_ng_v1            for MBHP_CORE_STM32F4  ... ok (37 warnings)
Building midibox_ng_v1            for MBHP_CORE_LPC17    ... ok (20 warnings)
Building midibox_ng_v1            for MBHP_CORE_STM32    ... ok (18 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (37, 9 of them in apps/controllers/midibox_ng_v1)
  ok      MBHP_CORE_LPC17: no new warnings (20, 9 of them in apps/controllers/midibox_ng_v1)
  ok      MBHP_CORE_STM32: no new warnings (18, 9 of them in apps/controllers/midibox_ng_v1)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
LCD after 1 s:
  | MIDIbox NG V1.038                       
  | (C) 2026 T.Klose                        
LCD while button 1 is pressed:
  | Button #  1 127*                        
  |                                         
  ok      boot message 'MIDIbox NG' after 1 s
  ok      no SD card error on the LCD
MIDI OUT1: fc 90 24 7f 24 00
  ok      button 1: Note On and Off C-2 (90 24 7f 24 00) at MIDI OUT1
  ok      button 1: shown on the LCD ('Button #  1 127')
  ok      button 1: LED 1 on while pressed, off afterwards
  ok      MIDI IN1: received note C#2 switches LED 2 on
Terminal output (149 lines), excerpt:
  | Welcome to MIDIbox NG V1.038!
  |   system:                           print system info
  |   help:                             this page
  | Application: MIDIbox NG V1.038
  | Event Pool Number of Items: 198
  | Event Pool Allocation: 8636 of 65536 bytes (13%)
  | [......a] 00/00/-20  00:00:00 AM     43661 DEFAULT.NGC
  | [......a] 00/00/-20  00:00:00 AM     584 DEFAULT.NGL
  | [......a] 00/00/-20  00:00:00 AM     251 DEFAULT.BIN
  | [......a] 00/00/-20  00:00:00 AM     520 DEFAULT.NGS
  | [......a] 00/00/-20  00:00:00 AM     3124 DEFAULT.NGK
  ok      terminal: 'help' answers with 'Welcome to MIDIbox NG'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      terminal: 'system' shows the event pool of the default configuration (198 items)
  ok      SD card: default files .NGC .NGL .NGS .NGK created (missing: none)
```

</details>

<details><summary>Output of <code>virtual/patch</code>: passed</summary>

```text
Terminal output of 'load TEST':
  | [MBNG_FILE_C] Event Pool Number of Items: 4
  | [MBNG_FILE_C] Event Pool Allocation: 146 of 65536 bytes (0%)
  | [MBNG_FILE_L] new TEST.BIN file has been successfully created.
  | [MBNG_FILE_L] 1 labels found in /TEST.BIN file
  | Patch 'TEST' loaded from SD Card!
LCD at the end:
  | Enc   4 TEST                            
  | Script started                          
MIDI OUT1: fc b0 10 01 10 02 10 03 10 04 b1 14 7f 14 00 92 3c 64 3c 00
  ok      patch TEST loaded from the SD card
  ok      no errors or warnings in the .NGC, .NGL and .NGR file
  ok      script: section 0 executed after loading ('Script started' on the LCD)
  ok      encoder: 4 edges send CC#16 up to 4 (b0 10 ... 10 04) at MIDI OUT1
  ok      encoder: value and label on the LCD ('Enc   4')
  ok      button 1 (toggle): CC#20 127, then 0 (b1 14 7f 14 00)
  ok      button 1: LED 1 on after the first, off after the second press
  ok      button 2: the script sends a note (92 3c 64 3c 00)
  ok      button 2: LED 5 is switched on after the script delay of 100 ms
  ok      MIDI IN1: received CC#30 switches LED 9 on and off
```

</details>

<details><summary>Output of <code>virtual/locks</code>: passed</summary>

```text
loading started at 1514.579 ms, line end of 'sdcard' sent at 1599 ms, first motorfader value at 1783.798 ms
  ok      line end of 'sdcard' sent while the files were loaded
  ok      loading isn't blocked: all 8 motorfader values sent (8)
  ok      'sdcard' is answered: DEFAULT.NGS in the directory
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/locks_lcd</code>: passed</summary>

```text
LCD at the end:
  | Script finished 65 66 67 68 69 70 71 N  
  |  72 73 74 75 76 77 78 79 80 81 82 83    
  ok      'lcd' commands executed while the script updates the LCD (40)
  ok      the script runs until its end ('Script finished' on the LCD)
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/locks_snapshot</code>: passed</summary>

```text
  | [......a] 00/00/-20  00:00:00 AM     884 DEFAULT.NGS
  |  * Snapshot 0 *  mp                     
  |  * stored!    *                         
  |  * Snapshot 0 *  mp                     
  |  * restored!  *                         
storing started at 4815.787 ms, line end of 'sdcard' sent at 4818 ms, stored at 5060 ms
  ok      'sdcard' was sent while the snapshot is stored
  ok      'sdcard' waits until the snapshot is stored: DEFAULT.NGS has 884 bytes
  ok      menu: 'Snapshot 0 stored!'
  ok      menu: 'Snapshot 0 restored!'
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIOS32' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (MIDIbox NG V1.038)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
  ok      query after the upload: the core runs 'MIDIbox NG V1.038'
Terminal output of 'help' (74 lines):
  | Welcome to MIDIbox NG V1.038!
  | Following commands are available:
  |   system:                           print system info
  |   memory:                           print memory allocation info
  |   sdcard:                           print SD Card info
  |   sdcard_format:                    formats the SD Card (you will be asked for confirmation)
  |   network:                          print network info
  |   set dhcp <on|off>:                enables/disables DHCP
  |   set ip <address>:                 changes IP address
  |   set netmask <mask>:               changes netmask
  |   set gateway <address>:            changes gateway address
  |   set osc_remote <con> <address>:   changes OSC Remote Address
  |   set osc_remote_port <con> <port>: changes OSC Remote Port (1024..65535)
  |   set osc_local_port <con> <port>:  changes OSC Local Port (1024..65535)
  |   set osc_mode <con> <mode>:        changes OSC Transfer Mode (0..4)
  |   set udpmon <0..4>:                enables UDP monitor (verbose level: 0)
  |   keyboard <1|2> (or kb <1|2>):     print current configuration of given keyboard number
  |   set kb <1|2> debug <on|off>:      enables/disables debug mode (not stored in EEPROM)
  |   set kb <1|2> note_offset <0-127>: selects the note offset (transpose)
  |   set kb <1|2> rows <0-16>:         how many rows should be scanned? (0=off)
  |   set kb <1|2> velocity <on|off>:   keyboard supports break and make contacts
  |   set kb <1|2> release_velocity <on|off>: keyboard supports NoteOff velocity
  |   set kb <1|2> optimized <on|off>:        make contacts only scanned if break contacts activated
  |   set kb <1|2> dout_sr1 <0-32>:            selects first DOUT shift register (0=off)
  |   set kb <1|2> dout_sr2 <0-32>:            selects second DOUT shift register (0=off)
  |   set kb <1|2> din_sr1 <0-32>:             selects first DIN shift register (0=off)
  |   set kb <1|2> din_sr2 <0-32>:             selects second DIN shift register (0=off)
  |   set kb <1|2> din_key_offset <0-127>:    selects the key offset between DIN1 and DIN2
  |   set kb <1|2> din_inverted <on|off>:     DINs inverted?
  |   set kb <1|2> break_inverted <on|off>:   Only break contacts inverted?
  |   set kb <1|2> make_debounced <on|off>:   Make contacts will be debounced
  |   set kb <1|2> break_is_make <on|off>:    Break contact will act like Make and trigger a note
  |   set kb <1|2> delay_fastest <0-65535>:   fastest delay for velocity calculation
  |   set kb <1|2> delay_fastest_black_keys <0-65535>: optional fastest delay for black keys
  |   set kb <1|2> delay_fastest_release <0-65535>: opt. fastest release delay for velocity calculation
  |   set kb <1|2> delay_fastest_release_black_keys <0-65535>: opt.fastest release delay for black keys
  |   set kb <1|2> delay_slowest <0-65535>:   slowest delay for velocity calculation
  |   set kb <1|2> delay_slowest_release <0-65535>: slowest release delay for velocity calculation
  |   set kb <1|2> key_calibration <on|off>               enables/disables key calibration
  |   set kb <1|2> key_calibration clean                  clears calibration data
  |   set kb <1|2> key_calibration_value <key> <delay>    directly sets delay value
  |   set midimon <on|off>:             enables/disables the MIDI monitor
  |   set midimon_filter <on|off>:      enables/disables MIDI monitor filters
  |   set midimon_tempo <on|off>:       enables/disables the tempo display
  |   router:                           print MIDI router info
  |   set router <node> <in-port> <off|channel|all> <out-port> <off|channel|all>: change router setting
  |   set mclk_in  <in-port>  <on|off>: change MIDI IN Clock setting
  |   set mclk_out <out-port> <on|off>: change MIDI OUT Clock setting
  |   testaoutpin:    type this command to get further informations about this testmode.
  |   caliaout:       type this command to get further informations about this testmode.
  |   testlcdpin:     type this command to get further informations about this testmode.
  |   set dout <pin> <0|1>:             directly sets DOUT (all or 0..255) to given level (1 or 0)
  |   show douts:                       prints the current DOUT patterns
  |   set debug <on|off>:               enables debug messages (current: on)
  |   set autoload <on|off>:            enables autoload after filebrowser upload (current: on)
  |   save <name>:                      stores current config on SD Card
  |   load <name>:                      restores config from SD Card
  |   save_ngk <name>:                  only store keyboard calibration data
  |   show file:                        shows the current configuration file
  |   show pool:                        shows the items of the event pool
  |   show poolbin:                     shows the event pool in binary format
  |   show id <element>:<id>            shows informations about the given element id (e.g. BUTTON:1)
  |   show hw_id <element>:<hw_id>      shows informations about the given element hw_id (e.g. BUTTON:1)
  |   show ngr_tokens:                  shows .NGR token information
  |   lcd <string>:                     directly prints a string on LCD (can be formatted!)
  |   run [<section>] [<value>]:        executes the .NGR script with the optional section and value
  |   ngr_value:                        value used for 'run' (without parameter) and 'ngr' (is: 0)
  |   ngr_section:                      section used for 'run' (without parameter) and 'ngr' (is: 0)
  |   ngr <command>:                    directly executes a NGR command
  |   ngc <command>:                    directly executes a NGC command
  |   msd <on|off>:                     enables Mass Storage Device driver
  |   reset:                            resets the MIDIbox (!)
  |   help:                             this page
  |   exit:                             (telnet only) exits the terminal
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to MIDIbox NG V1.038!'
  ok      help: 72 commands listed, from 'system' to 'help'
Terminal output of 'sdcard' (card data only, without serial number):
  | SD Card Informations
  | ====================
  | --------------------
  | CID:
  | - ManufacturerID:
  | - OEM AppliID:
  | - ProdName: SD04G
  | - ProdRev: 48
  | - Reserved1: 1
  | - ManufactDate: 183
  | - msd_CRC: 0x4a
  | - Reserved2: 1
  | --------------------
  | --------------------
  | - CSDStruct: 1
  | - SysSpecVersion: 0
  | - Reserved1: 0
  | - TAAC: 14
  | - NSAC: 0
  | - MaxBusClkFrec: 50
  | - CardComdClasses: 1461
  | - RdBlockLen: 9
  | - PartBlockRead: 0
  | - WrBlockMisalign: 0
  | - RdBlockMisalign: 0
  | - DSRImpl: 0
  | - Reserved2: 0
  | - DeviceSize: 7535
  | - MaxRdCurrentVDDMin: 0
  | - MaxRdCurrentVDDMax: 0
  | - MaxWrCurrentVDDMin: 0
  | - MaxWrCurrentVDDMax: 0
  | - DeviceSizeMul: 240
  | - EraseGrSize: 31
  | - EraseGrMul: 28
  | - WrProtectGrSize: 0
  | - WrProtectGrEnable: 0
  | - ManDeflECC: 0
  | - WrSpeedFact: 2
  | - MaxWrBlockLen: 9
  | - WriteBlockPaPartial: 0
  | - Reserved3: 0
  | - ContentProtectAppli: 0
  | - FileFormatGrouop: 0
  | - CopyFlag: 0
  | - PermWrProtect: 0
  | - TempWrProtect: 0
  | - FileFormat: 0
  | - ECC: 0
  | - msd_CRC: 0x50
  | - Reserved4: 1
  | --------------------
  | 
  | ... root directory: 264 entries
  ok      sdcard: card registers shown (CID and CSD)
  ok      query: the core still answers after sdcard
```

</details>

## Findings

- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 100 % (0.1 KB free), RAMAHB 97 % (1.1 KB free); STM32F103: RAM 97 % (1.7 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 3 of 4 tasks (up to 114 %); LPC1769 3 of 4 tasks (up to 124 %); STM32F103 1 of 4 tasks (up to 106 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 60, LPC1769 23, STM32F103 21.

![Memory consumption](memory.svg)

From the code review (AI, commit `1ca31e90`):

- RAM is the limit on the smaller cores: the LPC1769 has practically nothing left in both RAM areas and the STM32F103 very little, so a new static buffer must be paid for elsewhere; the STM32F407 still has most of its CCM RAM free (no DMA access).
- Scripts and patch loading set the worst case of the task stacks: on the STM32F407 a script started by a button or a received event runs in that task and can even load another patch there. The estimates include unlikely paths; a first measurement on hardware is well below the limit, a script started by a button is not measured yet (NG-TODO-2).
- Mutex order is critical: always MIDI OUT, LCD, SD card. Two deadlocks and an SD card access without mutex were fixed (NG-TODO-1, NG-TODO-3, NG-TODO-4; checked by the `virtual/locks*` tests and on hardware; a graphical LCD is not tested).
- The virtual tests (Renode, STM32F407 only) cover boot, default files, terminal, button, encoder, LEDs, LCD, labels, scripts and MIDI IN/OUT; analog inputs, CV, motorfaders, keyboards, matrices, RGB LEDs, OSC, USB and the other two cores are checked by hand; the device test checks only upload, `help` and `sdcard`.
- `src/mbng_event.c` builds some strings with `sprintf` from a buffer into itself (compiler warning `-Wrestrict`, only the output of `show pool`): works with the current library, but isn't valid C.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and background loop**: `src/app.c` connects the MIOS32 hooks to the `MBNG_*` modules, creates 5 mutexes and does most of the slow work in `APP_Background()`.
- **Event engine**: `src/mbng_event.c` holds all control elements as items in the event pool and handles sending, receiving, forwarding, banks, conditions, maps and meta functions.
- **Inputs**: `mbng_din.c`, `mbng_enc.c`, `mbng_ain.c`, `mbng_ainser.c`, `mbng_matrix.c` (button matrices), `mbng_kb.c`, `mbng_mf.c` (motorfaders).
- **Outputs**: `mbng_dout.c`, `mbng_matrix.c` (LED matrices), `mbng_rgbled.c`, `mbng_cv.c`, `mbng_lcd.c`, `mbng_dio.c`.
- **Hardware configuration**: `mbng_patch.c`, set by the configuration file.
- **SD card files**: `mbng_file_c.c` (`.NGC` configuration), `mbng_file_l.c` (`.NGL` labels), `mbng_file_r.c` (`.NGR` run script), `mbng_file_s.c` (`.NGS` snapshots), `mbng_file_k.c` (`.NGK` keyboard calibration).
- **User access**: MIOS terminal in `terminal.c`, menu at the J10 buttons in `scs_config.c` (`modules/scs`).
- **MIOS32 modules**: MIDI router and monitor, OSC server and client (`modules/uip_task_standard`), `sequencer` (MIDI clock), `keyboard`, `ainser`, `aout`, `max72xx`, `ws2812`, `fatfs`.

| Task | Priority | Job |
|---|---|---|
| idle task, `APP_Background()` | 0 | menu, LCD, scripts, RGB LEDs, event tick, SD card check and file loading |
| `TASK_Hooks` | +3 | buttons, encoders, analog inputs, CV, keyboards |
| `TASK_MIDI_Hooks` | +3 | MIDI IN, SysEx, terminal, MIDI clock |
| uIP task | +3 | Ethernet, OSC |
