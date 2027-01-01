# MIDIO128 V3 - Review

A MIDI interface of the MIDIbox platform for organs and other instruments with many contacts: up to 128 digital inputs send MIDI events, up to 128 digital outputs are switched by MIDI events, plus scan matrices, pots, a MIDI file player and recorder, a MIDI router and OSC; it is configured with patch files on an SD card and runs on the STM32F407, LPC1769 and STM32F103 core modules.

Measured 2027-01-01, commit `8f8f0db5` + uncommitted changes (`make gen_review`) · AI part 2027-01-01, commit `8f8f0db5`

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 9s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 6s, 3 of 3 checks ok |
| ⬜ not available | `virtual/boot` | virtual prototype (Renode): boot, boot message, terminal command, a button press, MIDI out | not written yet (MIOS32-TODO-2) |
| ✅ passed | `virtual/osc` | OSC and MIDI at the same time: nothing lost, order of the locks, SD card and Ethernet at J16 | 109s, 12 of 12 checks ok |
| ✅ passed | `virtual/matrix` | two scan matrices played at the same time: nothing lost, no wrong events | 15s, 7 of 7 checks ok |
| ⬜ not available | `device/boot` | physical device (MIOS Studio): upload, boot message, terminal command | not written yet (MIOS32-TODO-3) |

6 expected · 4 passed · 0 failed · 2 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midio128_v3              for MBHP_CORE_STM32F4  ... ok
Building midio128_v3              for MBHP_CORE_LPC17    ... ok
Building midio128_v3              for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midio128_v3              MBHP_CORE_STM32F4   214.1K/1024.0K   809.9K    47.7K/128.0K    80.3K    0.0K/64.0K       0       0     51/51
midio128_v3              MBHP_CORE_LPC17      150.6K/512.0K   361.4K     24.0K/32.0K     8.0K   31.7K/32.0K     -16       0     10/10
midio128_v3              MBHP_CORE_STM32      158.0K/512.0K   354.0K     43.9K/64.0K    20.1K             -     -16       0       8/8

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midio128_v3              MBHP_CORE_STM32F4  TASK_Hooks                 1304   1024  127%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MIDIO_DIN_NotifyToggle>MID_FILE_Receive>...  <-- WARNING
midio128_v3              MBHP_CORE_STM32F4  TASK_MIDI_Hooks            1644   2048   80%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_SYSEX_Parser>MIDIO_SYSEX_Parser>...
midio128_v3              MBHP_CORE_STM32F4  UIP_TASK_Handler           1016   2048   49%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midio128_v3              MBHP_CORE_STM32F4  TASK_Period_1mS            1448   1024  141%  SEQ_Handler>MID_FILE_SetRecordMode>SEQ_PlayFile>MID_FILE_open>...  <-- WARNING
midio128_v3              MBHP_CORE_STM32F4  TASK_Period_1mS_LP          636   2048   31%  SCS_Tick>SCS_LCD_PrintFormattedString>vsprintf>print>...
midio128_v3              MBHP_CORE_STM32F4  TASK_Period_1mS_SD         1580   2048   77%  MIDIO_FILE_LoadAllFiles>MIDIO_FILE_P_Load>MIDIO_FILE_P_Read>FILE_ReadOpen>...
midio128_v3              MBHP_CORE_LPC17    TASK_Hooks                 1272   1024  124%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MIDIO_DIN_NotifyToggle>MID_FILE_Receive>...  (accepted worst case)
midio128_v3              MBHP_CORE_LPC17    TASK_MIDI_Hooks            1612   2048   78%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_SYSEX_Parser>MIDIO_SYSEX_Parser>...
midio128_v3              MBHP_CORE_LPC17    UIP_TASK_Handler            940   2048   45%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendDebugStringBody>...
midio128_v3              MBHP_CORE_LPC17    TASK_Period_1mS            1416   1024  138%  SEQ_Handler>MID_FILE_SetRecordMode>SEQ_PlayFile>MID_FILE_open>...  (accepted worst case)
midio128_v3              MBHP_CORE_LPC17    TASK_Period_1mS_LP          636   2048   31%  SCS_Tick>SCS_LCD_PrintFormattedString>vsprintf>print>...
midio128_v3              MBHP_CORE_LPC17    TASK_Period_1mS_SD         1548   2048   75%  MIDIO_FILE_LoadAllFiles>MIDIO_FILE_P_Load>MIDIO_FILE_P_Read>FILE_ReadOpen>...
midio128_v3              MBHP_CORE_STM32    TASK_Hooks                 1300   1024  126%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MIDIO_DIN_NotifyToggle>MID_FILE_Receive>...  (accepted worst case)
midio128_v3              MBHP_CORE_STM32    TASK_MIDI_Hooks            1632   2048   79%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_SYSEX_Parser>MIDIO_SYSEX_Parser>...
midio128_v3              MBHP_CORE_STM32    UIP_TASK_Handler           1012   2048   49%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midio128_v3              MBHP_CORE_STM32    TASK_Period_1mS            1444   1024  141%  SEQ_Handler>MID_FILE_SetRecordMode>SEQ_PlayFile>MID_FILE_open>...  (accepted worst case)
midio128_v3              MBHP_CORE_STM32    TASK_Period_1mS_LP          636   2048   31%  SCS_Tick>SCS_LCD_PrintFormattedString>vsprintf>print>...
midio128_v3              MBHP_CORE_STM32    TASK_Period_1mS_SD         1576   2048   76%  MIDIO_FILE_LoadAllFiles>MIDIO_FILE_P_Load>MIDIO_FILE_P_Read>FILE_ReadOpen>...

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midio128_v3              for MBHP_CORE_STM32F4  ... ok (28 warnings)
Building midio128_v3              for MBHP_CORE_LPC17    ... ok (7 warnings)
Building midio128_v3              for MBHP_CORE_STM32    ... ok (5 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (28, 1 of them in apps/controllers/midio128_v3)
  ok      MBHP_CORE_LPC17: no new warnings (7, 1 of them in apps/controllers/midio128_v3)
  ok      MBHP_CORE_STM32: no new warnings (5, 1 of them in apps/controllers/midio128_v3)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/osc</code>: passed</summary>

```text
  ok      400 OSC messages received: 400, forwarded to OUT1: 400
  ok      200 CCs received at IN2, forwarded to OSC1: 200
  ok      terminal still alive: 'help' is answered
Locks taken while others were held (<held> <taken>: count):
  MIDIOUT UIP: 39
  SDCard MIDIOUT: 1131
  SDCard UIP: 160
  SDCard+MIDIOUT UIP: 1102
  SDCard+MIDIOUT+UIP MIDIIN: 250
  ok      the test covers SDCard -> MIDIOUT, SDCard -> UIP, MIDIOUT -> UIP and recorded OSC events (36)
  ok      terminal still alive with UDP monitor
  ok      SDCard is taken first
  ok      MIDIOUT isn't taken after UIP or MIDIIN
  ok      UIP isn't taken after MIDIIN
  ok      4 SysEx strings in a bundle (UDP monitor off), answers: DPDP
  ok      4 SysEx strings in a bundle (UDP monitor on), answers: DPDP
  ok      J16: 132 SD card commands, Ethernet chip accessed 2614 times, during a command of the SD card: 0
  ok      J16: SD card is read, terminal still alive
```

</details>

<details><summary>Output of <code>virtual/matrix</code>: passed</summary>

```text
  ok      hold: held key of matrix 2: 2 events (expected: 2)
  ok      hold: 8 keys of matrix 1: 16 events (expected: 16)
  ok      play: 32 key presses of matrix 2 while matrix 1 changes permanently: 64 events (expected: 64)
  ok      play: keys of matrix 2 are reported after max. 9 ms (allowed: 20)
  ok      no contact is handled as normal button: 0 events
  ok      all 5 results available
  ok      the terminal still answers ('help')
```

</details>

## Findings

- ⬜ 2 of 6 tests didn't run: `virtual/boot`, `device/boot`.
- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAMAHB 99 % (0.3 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 2 of 6 tasks (up to 141 %); LPC1769 2 of 6 tasks (up to 138 %); STM32F103 2 of 6 tasks (up to 141 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 51, LPC1769 10, STM32F103 8.

![Memory consumption](memory.svg)

From the code review (AI, commit `8f8f0db5`):

- Mutex order is critical and differs from MIDIbox NG and SEQ V4: SD card, MIDI OUT, uIP, MIDI IN, J16 (`src/tasks.h`). The sequencer holds the SD card while it sends events, so the order can't be taken over from the other applications; checked by `virtual/osc`.
- Two static stack estimates exceed the configured size on all cores, both around the MIDI file recorder: `TASK_Period_1mS` (song change after recording) and `TASK_Hooks` (button pressed while recording). No crash is known. Larger stacks would be easy on the STM32F407; on the LPC1769 the heap is in the AHB RAM, which is nearly full.
- The setting `DebounceCtr` of the patch file is stored, but not used: the matrices always debounce with a fixed value, buttons not at all (`src/midio_matrix.c`, `src/midio_din.c`).
- The virtual tests (Renode, STM32F407 only) cover OSC, MIDI, locks, the access to J16 and two scan matrices. There is no boot and no device test: buttons, pots, outputs, menu, patch files, SysEx dumps and the sound result of the MIDI file player are checked by hand.
- USB mass storage is only available on the LPC1769 and STM32F103. Accepted limitation: on the STM32F103 with Ethernet module, both chips at J16 can still be accessed at the same time while the SD card is mounted via USB.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and tasks**: `src/app.c` connects the MIOS32 hooks to the modules, creates three tasks and four mutexes (`src/tasks.h`), checks the SD card and runs the USB mass storage mode.
- **Patch**: `midio_patch.c` holds the configuration of all pins, matrices, ports and flags; `midio_file.c` and `midio_file_p.c` read and write it as `.MIO` file (text, CSV).
- **Inputs**: `midio_din.c` (buttons: normal, on only, toggle), `midio_matrix.c` (up to 16 matrices of 8x8 contacts), `midio_ain.c` (pots at the core module and at AINSER64 modules).
- **Outputs**: `midio_dout.c` switches the output pins with received MIDI events, and optionally with the input pins.
- **MIDI files**: `seq.c` (player, tempo, song selection) and `mid_file.c` (access to the `.MID` files, recorder) on top of `modules/midifile` and `modules/sequencer`.
- **User access**: menu with LCD, 6 buttons and encoder in `scs_config.c` (`modules/scs`), MIOS terminal in `terminal.c`, patch dumps via SysEx in `midio_sysex.c` (`doc/midio128_sysex_implementation.txt`).
- **MIOS32 modules**: `midi_router` (16 nodes), `midimon` (MIDI monitor), `uip_task_standard` (Ethernet, OSC), `ainser`, `fatfs`, `file`, `msd` (USB mass storage), `app_lcd`.

| Task | Priority | Job |
|---|---|---|
| `TASK_Hooks` | MIOS32 | buttons, menu encoder, pots at the core module |
| `TASK_MIDI_Hooks` | MIOS32 | MIDI IN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | +3 | MIDI file player and recorder, scheduled MIDI events, matrices, AINSER64 |
| `TASK_Period_1mS_LP` | +2 | menu, MIDI monitor |
| `TASK_Period_1mS_SD` | +2 | SD card check and patch loading, USB mass storage |
| uIP task | +3 | Ethernet, OSC |
