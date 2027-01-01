# MIDIO128 V3 - Review

A MIDI interface of the MIDIbox platform for organs and other instruments with many contacts: up to 128 digital inputs send MIDI events, up to 128 digital outputs are switched by MIDI events, plus scan matrices, pots, a MIDI file player and recorder, a MIDI router and OSC; it is configured with patch files on an SD card and runs on the STM32F407, LPC1769 and STM32F103 core modules.

Measured 2027-01-01, commit `d47e15d1` (`make gen_review`) · AI part 2027-01-01, commit `d47e15d1`

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 7s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 5s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | boots with an empty SD card: boot message, default file, terminal, button, DOUT, MIDI IN and OUT | 13s, 9 of 9 checks ok |
| ✅ passed | `virtual/osc` | OSC and MIDI at the same time: nothing lost, order of the locks, SD card and Ethernet at J16 | 95s, 12 of 12 checks ok |
| ✅ passed | `virtual/matrix` | two scan matrices played at the same time: nothing lost, no wrong events | 15s, 7 of 7 checks ok |
| ✅ passed | `virtual/debounce` | bouncing buttons with and without DebounceCtr | 12s, 4 of 4 checks ok |
| ✅ passed | `virtual/recorder` | buttons are recorded to a .MID file and played again; stack use of the tasks | 43s, 6 of 6 checks ok |
| ✅ passed | `virtual/midiout` | SysEx answers and events of all tasks at the same port: nothing mixed, nothing lost | 17s, 8 of 8 checks ok |
| ✅ passed | `virtual/ai_remote` | terminal commands ai button, enc, lcd, stack: same effect and same display as by hand | 46s, 24 of 24 checks ok |
| ✅ passed | `device/boot` | upload to a core module, boot message, terminal help and sdcard | 24s, 9 of 9 checks ok |
| ✅ passed | `device/remote` | menu operated with ai button, enc, lcd; free stacks and heap, SD card unchanged | 15s, 11 of 11 checks ok |

11 expected · 11 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midio128_v3              for MBHP_CORE_STM32F4  ... ok
Building midio128_v3              for MBHP_CORE_LPC17    ... ok
Building midio128_v3              for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midio128_v3              MBHP_CORE_STM32F4   218.1K/1024.0K   805.9K    47.7K/128.0K    80.3K    0.0K/64.0K       0       0     51/51
midio128_v3              MBHP_CORE_LPC17      154.5K/512.0K   357.5K     24.0K/32.0K     8.0K   31.7K/32.0K       0       0     10/10
midio128_v3              MBHP_CORE_STM32      162.1K/512.0K   349.9K     43.9K/64.0K    20.1K             -       0       0       8/8

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midio128_v3              MBHP_CORE_STM32F4  TASK_Hooks                 1320   1024  128%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MIDIO_DIN_NotifyToggle>MID_FILE_Receive>...  <-- WARNING
midio128_v3              MBHP_CORE_STM32F4  TASK_MIDI_Hooks            1660   2048   81%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_SYSEX_Parser>MIDIO_SYSEX_Parser>...
midio128_v3              MBHP_CORE_STM32F4  UIP_TASK_Handler           1032   2048   50%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midio128_v3              MBHP_CORE_STM32F4  TASK_Period_1mS            1464   1024  142%  SEQ_Handler>MID_FILE_SetRecordMode>SEQ_PlayFile>MID_FILE_open>...  <-- WARNING
midio128_v3              MBHP_CORE_STM32F4  TASK_Period_1mS_LP          636   2048   31%  SCS_Tick>SCS_LCD_PrintFormattedString>vsprintf>print>...
midio128_v3              MBHP_CORE_STM32F4  TASK_Period_1mS_SD         1596   2048   77%  MIDIO_FILE_LoadAllFiles>MIDIO_FILE_P_Load>MIDIO_FILE_P_Read>FILE_ReadOpen>...
midio128_v3              MBHP_CORE_LPC17    TASK_Hooks                 1272   1024  124%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MIDIO_DIN_NotifyToggle>MID_FILE_Receive>...  (accepted worst case)
midio128_v3              MBHP_CORE_LPC17    TASK_MIDI_Hooks            1612   2048   78%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_SYSEX_Parser>MIDIO_SYSEX_Parser>...
midio128_v3              MBHP_CORE_LPC17    UIP_TASK_Handler            940   2048   45%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendDebugStringBody>...
midio128_v3              MBHP_CORE_LPC17    TASK_Period_1mS            1416   1024  138%  SEQ_Handler>MID_FILE_SetRecordMode>SEQ_PlayFile>MID_FILE_open>...  (accepted worst case)
midio128_v3              MBHP_CORE_LPC17    TASK_Period_1mS_LP          636   2048   31%  SCS_Tick>SCS_LCD_PrintFormattedString>vsprintf>print>...
midio128_v3              MBHP_CORE_LPC17    TASK_Period_1mS_SD         1548   2048   75%  MIDIO_FILE_LoadAllFiles>MIDIO_FILE_P_Load>MIDIO_FILE_P_Read>FILE_ReadOpen>...
midio128_v3              MBHP_CORE_STM32    TASK_Hooks                 1316   1024  128%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MIDIO_DIN_NotifyToggle>MID_FILE_Receive>...  (accepted worst case)
midio128_v3              MBHP_CORE_STM32    TASK_MIDI_Hooks            1648   2048   80%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_SYSEX_Parser>MIDIO_SYSEX_Parser>...
midio128_v3              MBHP_CORE_STM32    UIP_TASK_Handler           1028   2048   50%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midio128_v3              MBHP_CORE_STM32    TASK_Period_1mS            1460   1024  142%  SEQ_Handler>MID_FILE_SetRecordMode>SEQ_PlayFile>MID_FILE_open>...  (accepted worst case)
midio128_v3              MBHP_CORE_STM32    TASK_Period_1mS_LP          636   2048   31%  SCS_Tick>SCS_LCD_PrintFormattedString>vsprintf>print>...
midio128_v3              MBHP_CORE_STM32    TASK_Period_1mS_SD         1592   2048   77%  MIDIO_FILE_LoadAllFiles>MIDIO_FILE_P_Load>MIDIO_FILE_P_Read>FILE_ReadOpen>...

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

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
LCD after 0.5 s:
  | MIDIO 128 V3.022                        
  | (C) 2026 T.Klose                        
LCD after 5.4 s:
  | No .MID File    1. 1                    
  | PLAY   <    >   MENU                    
  ok      boot message 'MIDIO 128 V3.022'
  ok      main page: no .MID file on the card, no SD card error
MIDI OUT1: b0 7b 00 79 00 b1 7b 00 79 00 b2 7b 00 79 00 b3 7b 00 79 00 b4 7b 00 79 00 b5 7b 00 79 00 b6 7b 00 79 00 b7 7b 00 79 00 b8 7b 00 79 00 b9 7b 00 79 00 ba 7b 00 79 00 bb 7b 00 79 00 bc 7b 00 79 00 bd 7b 00 79 00 be 7b 00 79 00 bf 7b 00 79 00 fc b0 7b 00 79 00 b1 7b 00 79 00 b2 7b 00 79 00 b3 7b 00 79 00 b4 7b 00 79 00 b5 7b 00 79 00 b6 7b 00 79 00 b7 7b 00 79 00 b8 7b 00 79 00 b9 7b 00 79 00 ba 7b 00 79 00 bb 7b 00 79 00 bc 7b 00 79 00 bd 7b 00 79 00 be 7b 00 79 00 bf 7b 00 79 00 fc 90 30 7f 30 00
  ok      button 1: Note On and Off (90 30 7f 30 00) at MIDI OUT1
  ok      button 1: DOUT 1 on while pressed, off afterwards
  ok      MIDI IN1: the received note 31 switches DOUT 2 on
  ok      terminal: 'help' answers with 'Welcome to MIDIO 128 V3.022!'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      SD card: default file DEFAULT.MIO created
  ok      SD card: never accessed with interrupts switched off (239 commands, 0 with interrupts off)
```

</details>

<details><summary>Output of <code>virtual/osc</code>: passed</summary>

```text
  ok      400 OSC messages received: 400, forwarded to OUT1: 400
  ok      200 CCs received at IN2, forwarded to OSC1: 200
  ok      terminal still alive: 'help' is answered
Locks taken while others were held (<held> <taken>: count):
  MIDIOUT UIP: 23
  SDCard MIDIOUT: 1154
  SDCard+MIDIOUT UIP: 1280
  SDCard+MIDIOUT+UIP MIDIIN: 250
  ok      the test covers SDCard -> MIDIOUT, SDCard+MIDIOUT -> UIP, MIDIOUT -> UIP and recorded OSC events (44)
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
  ok      play: keys of matrix 2 are reported after max. 8 ms (allowed: 20)
  ok      no contact is handled as normal button: 0 events
  ok      all 5 results available
  ok      the terminal still answers ('help')
```

</details>

<details><summary>Output of <code>virtual/debounce</code>: passed</summary>

```text
  ok      DebounceCtr 20: a bouncing button sends: on off (expected: on off)
  ok      two buttons with a distance of 5 ms: on off, on off; the second one after 17 ms (allowed: 25)
  ok      DebounceCtr 0: each change is sent: 14 events (expected: 14)
  ok      DebounceCtr 0: no delay of the second button: 1 ms (allowed: 3)
```

</details>

<details><summary>Output of <code>virtual/recorder</code>: passed</summary>

```text
  | [......a] 00/00/-20  00:00:00 AM     1955 REC1.MID
  ok      REC1.MID is on the SD card
  ok      buttons: 480 events sent while recording (expected: 480)
  ok      the recorded file is played: the same 480 events in the same order (640 played)
  ok      end of the song: the next file is started (more than 480 events played)
Stacks (task, used bytes, size):
  | Hooks 400 1024
  | MIDI_Hooks 952 2048
  | 1mS 512 1024
  | 1mS_LP 712 2048
  | 1mS_SD 712 2048
  | uIP 344 2048
  ok      stack of the task Hooks: 400 of 1024 bytes used, at least 128 free
  ok      stack of the task 1mS: 512 of 1024 bytes used, at least 128 free
```

</details>

<details><summary>Output of <code>virtual/midiout</code>: passed</summary>

```text
  ok      no message is mixed with the data of another task: 0 errors
  ok      patch dump: 24 complete blocks (expected: 24)
  ok      ping: 26 answers (24, and 2 of the terminal)
  ok      DIN pins: 48 events in the right order (expected: 48)
  ok      matrix: 48 events in the right order (expected: 48)
  ok      sequencer: 416 'all notes off' events (expected: at least 256)
  ok      all 6 results available
  ok      the terminal still answers ('help')
```

</details>

<details><summary>Output of <code>virtual/ai_remote</code>: passed</summary>

```text
  ok      each command is answered: 64 of 64 replies
  ok      rejected before the SD card is checked
  ok      all buttons and encoders are executed without timeout: 33 (expected: 33)
  ok      din0, din9: note on and off: 90307f 903000 90397f 903900 
  ok      din16..23 while recording: on and off of each: 90407f 904000 90417f 904100 90427f 904200 90437f 904300 90447f 904400 90457f 904500 90467f 904600 90477f 904700 
  ok      pin 43 of matrix 2: note on and off: 935a7f 935a00 
  ok      the recorded file REC1.MID is on the SD card
  ok      executed in the same task as real buttons (1mS MIDIO_MATRIX_NotifyToggle: 2, 1mS_LP SCS_DIN_NotifyToggle: 28, Hooks MIDIO_DIN_NotifyToggle: 20, Hooks SCS_ENC_MENU_NotifyChange: 6, )
main:
  | No .MID File    1. 1
  | PLAY   <    >   MENU
  ok      main: same content as the display
bpm:
  | No .MID File    1. 1
  |    Tempo: 125 BPM   
  ok      bpm: same content as the display
recpage:
  | No .MID File     BPM
  | REC   FRew FFwd  125
  ok      recpage: same content as the display
shl:
  | MIDI BPM  DOUT MSD  
  | PLAY Auto Off  ---- 
  ok      shl: same content as the display
menu:
  | Patch: DEFAULT     >
  | DIN  DOUT M8x8 AIN  
  ok      menu: same content as the display
menu2:
  | Patch: DEFAULT     ~
  | DOUT M8x8 AIN  AINS 
  ok      menu2: same content as the display
page:
  | Pin# DOUT Evn0 Evn1>
  |   0   1.7  90   30  
  ok      page: same content as the display
back:
  | REC1.MID        2. 1
  | PLAY   <    >   MENU
  ok      back: same content as the display
  ok      fast forward (2 times) and rewind in the recorder page: 3.1, 2.1
  ok      menu encoder in the main page: the tempo is displayed
  ok      exit, shift, soft4, encoder and soft1 change the page
  ok      exit: main page again
  task=MIDI_Hooks size=2048 used=952 free=1096
  task=Hooks size=1024 used=312 free=712
  task=1mS size=1024 used=584 free=440
  task=1mS_LP size=2048 used=632 free=1416
  task=1mS_SD size=2048 used=712 free=1336
  task=uIP size=2048 used=344 free=1704
  heap size=16384 free=1976 min_free=1976
  #end ok
  ok      stack: 6 tasks with valid values, heap
  ok      ai button and ai enc list the names
  ok      wrong parameters are rejected: 16 of 16
  ok      no output line is longer than 99 characters: 79
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIOS32' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (MIDIO 128 V3.022)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
  ok      query after the upload: the core runs 'MIDIO 128 V3.022'
Terminal output of 'help' (33 lines):
  | Welcome to MIDIO 128 V3.022!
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
  |   set midimon <on|off>:             enables/disables the MIDI monitor
  |   set midimon_filter <on|off>:      enables/disables MIDI monitor filters
  |   set midimon_tempo <on|off>:       enables/disables the tempo display
  |   router:                           print MIDI router info
  |   set router <node> <in-port> <off|channel|all> <out-port> <off|channel|all>: change router setting
  |   set mclk_in  <in-port>  <on|off>: change MIDI IN Clock setting
  |   set mclk_out <out-port> <on|off>: change MIDI OUT Clock setting
  |   testlcdpin:     type this command to get further informations about this testmode.
  |   set dout <pin> <0|1>:             directly sets DOUT (all or 0..127) to given level (1 or 0)
  |   save <name>:                      stores current config on SD Card
  |   load <name>:                      restores config from SD Card
  |   show file:                        shows the current configuration file
  |   msd <on|off>:                     enables Mass Storage Device driver
  |   ai help:                          commands for AI assistants, scripts and tests
  |   reset:                            resets the MIDIbox (!)
  |   help:                             this page
  |   exit:                             (telnet only) exits the terminal
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to MIDIO 128 V3.022!'
  ok      help: 31 commands listed, from 'system' to 'help'
Terminal output of 'sdcard' (card data only, without serial number):
  | SD Card Informations
  | ====================
  | --------------------
  | CID:
  | - ManufacturerID:
  | - OEM AppliID:
  | - ProdName: SD04G
  | - ProdRev: 48
  | - Reserved1: 82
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
  | ... root directory: 265 entries
  ok      sdcard: card registers shown (CID and CSD)
  ok      query: the core still answers after sdcard
```

</details>

<details><summary>Output of <code>device/remote</code>: passed</summary>

```text
  ok      the core runs 'MIDIO 128 V3.022'
  ok      each of the 167 commands is answered with ok: 167
  ok      110 buttons and encoders are executed without timeout
  | task=MIDI_Hooks size=2048 used=872 free=1176
  | task=Hooks size=1024 used=536 free=488
  | task=1mS size=1024 used=544 free=480
  | task=1mS_LP size=2048 used=560 free=1488
  | task=1mS_SD size=2048 used=720 free=1328
  | task=uIP size=2048 used=384 free=1664
  | heap size=16384 free=4032 min_free=4032
  ok      free stack of each task at least 128 bytes, free heap
  ok      SD card: same files before and after the test (265 entries)
  ok      main page is displayed
  ok      shift: page for MIDI, tempo, DOUT and mass storage
  ok      soft4: the menu is open
  ok      encoder: the menu is scrolled
  ok      soft1: the page DOUT is selected
  ok      exit (2 times): main page again
```

</details>

## Findings

- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAMAHB 99 % (0.3 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 2 of 6 tasks (up to 143 %); LPC1769 2 of 6 tasks (up to 138 %); STM32F103 2 of 6 tasks (up to 143 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 51, LPC1769 10, STM32F103 8.

![Memory consumption](memory.svg)

From the code review (AI, commit `d47e15d1`):

- Mutex order is critical and differs from MIDIbox NG and SEQ V4: SD card, MIDI OUT, uIP, MIDI IN, J16 (`src/tasks.h`). The sequencer holds the SD card while it sends events, so the order can't be taken over from the other applications; checked by `virtual/osc`. Every task has to take MIDI OUT before it sends, otherwise SysEx answers are damaged (`virtual/midiout`).
- Two static stack estimates exceed the configured size on all cores, both around the MIDI file recorder: `TASK_Period_1mS` (song change after recording) and `TASK_Hooks` (button pressed while recording). Measured in `virtual/recorder`, both use about half of their stack; errors of the SD card while recording aren't covered.
- Buttons are debounced with `DebounceCtr` of the patch file (all DIN pins together, `virtual/debounce`); the scan matrices always use a fixed value (`src/midio_matrix.c`).
- The virtual tests (Renode, STM32F407 only) cover boot, buttons, debouncing, two scan matrices, MIDI file recorder and player, OSC, locks, SysEx answers and the access to J16. Pots, most menu pages (they can be operated and read with the terminal commands `ai button`, `ai enc` and `ai lcd`), patch files and SysEx dumps are checked by hand; `device/remote` opens the main menu pages on hardware and checks the free stacks. Accepted limitation: SysEx messages of a .MID file are sent byte by byte, events of other tasks can be sent in between.
- USB mass storage is only available on the LPC1769 and STM32F103. Accepted limitation: on the STM32F103 with Ethernet module, both chips at J16 can still be accessed at the same time while the SD card is mounted via USB.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and tasks**: `src/app.c` connects the MIOS32 hooks to the modules, creates three tasks and four mutexes (`src/tasks.h`), checks the SD card and runs the USB mass storage mode.
- **Patch**: `midio_patch.c` holds the configuration of all pins, matrices, ports and flags; `midio_file.c` and `midio_file_p.c` read and write it as `.MIO` file (text, CSV).
- **Inputs**: `midio_din.c` (buttons: normal, on only, toggle), `midio_matrix.c` (up to 16 matrices of 8x8 contacts), `midio_ain.c` (pots at the core module and at AINSER64 modules).
- **Outputs**: `midio_dout.c` switches the output pins with received MIDI events, and optionally with the input pins.
- **MIDI files**: `seq.c` (player, tempo, song selection) and `mid_file.c` (access to the `.MID` files, recorder) on top of `modules/midifile` and `modules/sequencer`.
- **User access**: menu with LCD, 6 buttons and encoder in `scs_config.c` (`modules/scs`), MIOS terminal in `terminal.c`, remote control for tests (commands `ai ...`) in `terminal_ai.c`, patch dumps via SysEx in `midio_sysex.c` (`doc/midio128_sysex_implementation.txt`).
- **MIOS32 modules**: `midi_router` (16 nodes), `midimon` (MIDI monitor), `uip_task_standard` (Ethernet, OSC), `ainser`, `fatfs`, `file`, `msd` (USB mass storage), `app_lcd`.

| Task | Priority | Job |
|---|---|---|
| `TASK_Hooks` | MIOS32 | buttons, menu encoder, pots at the core module |
| `TASK_MIDI_Hooks` | MIOS32 | MIDI IN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | +3 | MIDI file player and recorder, scheduled MIDI events, matrices, AINSER64 |
| `TASK_Period_1mS_LP` | +2 | menu, MIDI monitor |
| `TASK_Period_1mS_SD` | +2 | SD card check and patch loading, USB mass storage |
| uIP task | +3 | Ethernet, OSC |
