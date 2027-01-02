# MIDIbox CV V2 - Review

A MIDI to CV interface with a built-in sound engine: eight CV channels with gates, each with voice, arpeggiator, bassline sequencer, two LFOs and two envelopes, plus clock outputs, scopes, patch banks on an SD card, a control surface and OSC; it runs on the STM32F407, LPC1769 and STM32F103 core modules.

Measured 2027-01-02, commit `0350cfeb` + uncommitted changes (`make gen_review`) · ⚠️ AI part 2027-01-01, commit `bd41c6f5`: **3 newer commit(s), may be outdated** (`make gen_review_all`)

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 9s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 7s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | boots and creates missing patch banks without stopping the sound engine; display, gate, terminal | 279s, 17 of 17 checks ok |
| ✅ passed | `virtual/engine` | tempo and pulses of the clock output, patches of all banks, MIDI port switches, encoders, wrong configuration lines | 118s, 10 of 10 checks ok |
| ✅ passed | `virtual/midiout` | parameter dump, encoders and terminal at the same port: nothing mixed, nothing lost | 38s, 6 of 6 checks ok |
| ✅ passed | `virtual/ai_remote` | terminal commands ai button, enc, lcd, stack: same effect and same display as by hand | 39s, 29 of 29 checks ok |
| ✅ passed | `device/boot` | upload to a core module, boot message, terminal help and sdcard | 33s, 10 of 10 checks ok |
| ✅ passed | `device/remote` | operated with ai button, enc, lcd; free stacks and heap, SD card unchanged | 20s, 12 of 12 checks ok |

8 expected · 8 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_cv_v2            for MBHP_CORE_STM32F4  ... ok
Building midibox_cv_v2            for MBHP_CORE_LPC17    ... ok
Building midibox_cv_v2            for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_cv_v2            MBHP_CORE_STM32F4   354.1K/1024.0K   669.9K    51.6K/128.0K    76.4K    0.0K/64.0K       0       0   102/102
midibox_cv_v2            MBHP_CORE_LPC17      280.0K/512.0K   232.0K     28.7K/32.0K     3.3K   28.2K/32.0K       0       0     71/71
midibox_cv_v2            MBHP_CORE_STM32      288.6K/512.0K   223.4K     46.3K/64.0K    17.7K             -       0       0     71/71

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_cv_v2            MBHP_CORE_STM32F4  TASK_Hooks                 1348   1500   89%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>_Z19MBCV_BUTTON_Handlermh>SCS_DIN_NotifyToggle>...
midibox_cv_v2            MBHP_CORE_STM32F4  TASK_MIDI_Hooks            1492   1500   99%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>_ZN15MbCvEnvironment11midiReceiveE18mios32_midi_port_t21mios32_midi_package_t>...  <-- WARNING
midibox_cv_v2            MBHP_CORE_STM32F4  UIP_TASK_Handler           1224   1500   81%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_cv_v2            MBHP_CORE_STM32F4  TASK_Period_1mS            1240   1500   82%  APP_TASK_Period_1mS>_ZN15MbCvEnvironment8tick_1mSEv>_ZN15MbCvEnvironment8bankLoadEhhb>MBCV_PATCH_Load>...
midibox_cv_v2            MBHP_CORE_STM32F4  TASK_Period_1mS_LP         1572   1500  104%  APP_TASK_Period_1mS_LP>SCS_Tick>SCS_DIN_NotifyToggle>SCS_ENC_MENU_NotifyChange>...  <-- WARNING
midibox_cv_v2            MBHP_CORE_STM32F4  TASK_Period_1mS_LP2         412   1500   27%  APP_TASK_Period_1mS_LP2>_ZN15MbCvEnvironment10tickScopesEv>_ZN9MbCvScope4tickEv>MIOS32_LCD_PrintFormattedString>...
midibox_cv_v2            MBHP_CORE_STM32F4  TASK_Period_1mS_SD         1404   1500   93%  APP_TASK_Period_1mS_SD>_Z22MBCV_FILE_LoadAllFilesh>_Z16MBCV_FILE_P_LoadPc>_Z16MBCV_FILE_P_ReadPc>...  <-- WARNING
midibox_cv_v2            MBHP_CORE_LPC17    TASK_Hooks                 1348   1500   89%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>_Z19MBCV_BUTTON_Handlermh>SCS_DIN_NotifyToggle>...
midibox_cv_v2            MBHP_CORE_LPC17    TASK_MIDI_Hooks            1476   1500   98%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>_ZN15MbCvEnvironment11midiReceiveE18mios32_midi_port_t21mios32_midi_package_t>...  <-- WARNING
midibox_cv_v2            MBHP_CORE_LPC17    UIP_TASK_Handler           1172   1500   78%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendPackage>...
midibox_cv_v2            MBHP_CORE_LPC17    TASK_Period_1mS            1240   1500   82%  APP_TASK_Period_1mS>_ZN15MbCvEnvironment8tick_1mSEv>_ZN15MbCvEnvironment8bankLoadEhhb>MBCV_PATCH_Load>...
midibox_cv_v2            MBHP_CORE_LPC17    TASK_Period_1mS_LP         1572   1500  104%  APP_TASK_Period_1mS_LP>SCS_Tick>SCS_DIN_NotifyToggle>SCS_ENC_MENU_NotifyChange>...  (accepted worst case)
midibox_cv_v2            MBHP_CORE_LPC17    TASK_Period_1mS_LP2         412   1500   27%  APP_TASK_Period_1mS_LP2>_ZN15MbCvEnvironment10tickScopesEv>_ZN9MbCvScope4tickEv>MIOS32_LCD_PrintFormattedString>...
midibox_cv_v2            MBHP_CORE_LPC17    TASK_Period_1mS_SD         1404   1500   93%  APP_TASK_Period_1mS_SD>_Z22MBCV_FILE_LoadAllFilesh>_Z16MBCV_FILE_P_LoadPc>_Z16MBCV_FILE_P_ReadPc>...  <-- WARNING
midibox_cv_v2            MBHP_CORE_STM32    TASK_Hooks                 1348   1500   89%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>_Z19MBCV_BUTTON_Handlermh>SCS_DIN_NotifyToggle>...
midibox_cv_v2            MBHP_CORE_STM32    TASK_MIDI_Hooks            1476   1500   98%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>_ZN15MbCvEnvironment11midiReceiveE18mios32_midi_port_t21mios32_midi_package_t>...  <-- WARNING
midibox_cv_v2            MBHP_CORE_STM32    UIP_TASK_Handler           1224   1500   81%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_cv_v2            MBHP_CORE_STM32    TASK_Period_1mS            1240   1500   82%  APP_TASK_Period_1mS>_ZN15MbCvEnvironment8tick_1mSEv>_ZN15MbCvEnvironment8bankLoadEhhb>MBCV_PATCH_Load>...
midibox_cv_v2            MBHP_CORE_STM32    TASK_Period_1mS_LP         1572   1500  104%  APP_TASK_Period_1mS_LP>SCS_Tick>SCS_DIN_NotifyToggle>SCS_ENC_MENU_NotifyChange>...  (accepted worst case)
midibox_cv_v2            MBHP_CORE_STM32    TASK_Period_1mS_LP2         412   1500   27%  APP_TASK_Period_1mS_LP2>_ZN15MbCvEnvironment10tickScopesEv>_ZN9MbCvScope4tickEv>MIOS32_LCD_PrintFormattedString>...
midibox_cv_v2            MBHP_CORE_STM32    TASK_Period_1mS_SD         1404   1500   93%  APP_TASK_Period_1mS_SD>_Z22MBCV_FILE_LoadAllFilesh>_Z16MBCV_FILE_P_LoadPc>_Z16MBCV_FILE_P_ReadPc>...  <-- WARNING

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midibox_cv_v2            for MBHP_CORE_STM32F4  ... ok (43 warnings)
Building midibox_cv_v2            for MBHP_CORE_LPC17    ... ok (32 warnings)
Building midibox_cv_v2            for MBHP_CORE_STM32    ... ok (32 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (43, 14 of them in apps/processing/midibox_cv_v2)
  ok      MBHP_CORE_LPC17: no new warnings (32, 20 of them in apps/processing/midibox_cv_v2)
  ok      MBHP_CORE_STM32: no new warnings (32, 20 of them in apps/processing/midibox_cv_v2)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
LCD, booting:
  | MIDIboxCV V2.001                        
  |                                         
LCD, creating the files:
  | Create Files        
  | STOP   <    >   MENU
LCD, main page:
  | DEFAULT  A001  [CV1]
  | STOP   <    >   MENU
  ok      boot message 'MIDIboxCV V2.001'
  ok      the menu encoder isn't moved by the start (next patch): 'SD Card?            '
  ok      'Create Files' is displayed meanwhile
  ok      main page: DEFAULT, patch A001, CV1
bank 3 and 4: 136 patches written from 6416.822 to 7142.657 ms
  ok      a patch is stored while the files are created (at 6721 ms)
  ok      patch C001 of the incomplete bank: not changed (CV1: MIDI channel 5)
  ok      patch C128: added, default settings (CV1: MIDI channel 1)
  ok      patch D001: default settings (CV1: MIDI channel 1), not the ones changed meanwhile
  ok      patch D128: default settings (CV1: MIDI channel 1), not the ones changed meanwhile
  ok      the sound engine never stops: max. 0.4 ms between two updates (normal: 0.4)
  ok      SD card: never accessed in a critical section (13175 commands, 0 in a critical section)
  ok      MIDI IN1: the received note switches the gate of CV1 on and off
  ok      terminal: a command sent while the files are created is answered
  ok      terminal: 'help' answers with 'Welcome to MIDIboxCV V2.001!'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      SD card: MBCV_B3.V2 is complete
  ok      SD card: DEFAULT.CV2 and MBCV_B4.V2 created
```

</details>

<details><summary>Output of <code>virtual/engine</code>: passed</summary>

```text
  ok      patch A002 is loaded and displayed: 'DEFAULT  A002  [CV1]'
  ok      patch B002 is loaded and displayed: 'DEFAULT  B002  [CV1]'
  ok      patch C002 is loaded and displayed: 'DEFAULT  C002  [CV1]'
  ok      patch D002 is loaded and displayed: 'DEFAULT  D002  [CV1]'
  ok      USB1 switched off, IN1 on: the note of IN1 is played
  ok      USB1 switched on, IN1 off: the note of IN1 is ignored
  ok      LRE1_ENC1 (encoder 4): speed of this encoder is changed (changed: 4)
  ok      update rate 2500 Hz: clock output with 48.1 Hz (120 BPM: 48), pulse width 2.0 ms (2)
  ok      update rate 500 Hz: clock output with 48.1 Hz (120 BPM: 48), pulse width 2.0 ms (2)
  ok      update rate 4000 Hz: clock output with 48.2 Hz (120 BPM: 48), pulse width 2.0 ms (2)
```

</details>

<details><summary>Output of <code>virtual/midiout</code>: passed</summary>

```text
  ok      undisturbed: 538 parameters received
  ok      no message is mixed with the data of another task: 0 errors
  ok      with encoders and terminal: 538 of 538 parameters in the right order
  ok      encoders: 97 changes sent (at least 10), 0 with a wrong number
  ok      MIOS Studio: 2 of 2 pings answered, 'help' complete
  ok      all 5 results available
```

</details>

<details><summary>Output of <code>virtual/ai_remote</code>: passed</summary>

```text
  ok      each command is answered: 61 of 61 replies
  ok      rejected before MBCV_HW.CV2 is read
  ok      all buttons and encoders are executed without timeout: 26 (expected: 26)
main:
  | DEFAULT  A001  [CV1]
  | STOP   <    >   MENU
  ok      main: same content as the display
cv3:
  | DEFAULT  A001  [CV3]
  | STOP   <    >   MENU
  ok      cv3: same content as the display
enc:
  | CV1 Voice           
  | Transp. Semi.:   5  
  ok      enc: same content as the display
play:
  | DEFAULT  A001  [CV1]
  | PLAY   <    >   MENU
  ok      play: same content as the display
next:
  | DEFAULT  A002  [CV1]
  | STOP   <    >   MENU
  ok      next: same content as the display
prev:
  | DEFAULT  A001  [CV1]
  | STOP   <    >   MENU
  ok      prev: same content as the display
shift:
  |       Enc Bank MSD  
  | Panic Cfg   1  ---- 
  ok      shift: same content as the display
menu:
  | DEFAULT  A001      >
  |  CV  ARP  LFO  ENV1 
  ok      menu: same content as the display
menu2:
  | DEFAULT  A001      ~
  | ARP  LFO  ENV1 ENV2 
  ok      menu2: same content as the display
page:
  |  CV   On  Mode Sort>
  |   1   [ ]  Up   [x] 
  ok      page: same content as the display
back:
  | DEFAULT  A001  [CV1]
  | STOP   <    >   MENU
  ok      back: same content as the display
lfo:
  |  CV  LFO  Ampl Rate>
  |   1    2   64  1.60 
  ok      lfo: same content as the display
env:
  |  CV  Ampl Dely Atk.>
  |   1   64    0    0  
  ok      env: same content as the display
back2:
  | DEFAULT  A001  [CV1]
  | STOP   <    >   MENU
  ok      back2: same content as the display
  ok      cv3: CV3 is selected
  ok      key5: gate of CV1 on as long as the key is pressed
  ok      lre2: the changed parameter is displayed
  ok      soft1 in the main page: clock stopped and started
  ok      soft3 and menu encoder: next and previous patch
  ok      shift, soft4, encoder and soft1 change the page, lfo2 and env1 select their page
  ok      exit: main page again
  ok      executed in the same task as real buttons (1mS_LP SCS_DIN_NotifyToggle: 20, Hooks APP_DIN_NotifyToggle: 4, Hooks APP_ENC_NotifyChange: 10)
  SD Card Informations
  ====================
  --------------------
  CID:
  - ManufacturerID:
  - OEM AppliID:
  - ProdName: RENOD
  - ProdRev: 0
  - ProdSN: 0x00000000
  - Reserved1: 129
  - ManufactDate: 296
  - msd_CRC: 0x00
  - Reserved2: 1
  --------------------
  --------------------
  - CSDStruct: 0
  - SysSpecVersion: 0
  - Reserved1: 0
  - TAAC: 0
  - NSAC: 0
  - MaxBusClkFrec: 50
  - CardComdClasses: 21
  - RdBlockLen: 9
  - PartBlockRead: 0
  - WrBlockMisalign: 0
  - RdBlockMisalign: 0
  - DSRImpl: 0
  - Reserved2: 0
  - DeviceSize: 255
  - MaxRdCurrentVDDMin: 0
  - MaxRdCurrentVDDMax: 0
  - MaxWrCurrentVDDMin: 0
  - MaxWrCurrentVDDMax: 0
  - DeviceSizeMul: 7
  - EraseGrSize: 0
  - EraseGrMul: 0
  - WrProtectGrSize: 0
  - WrProtectGrEnable: 0
  - ManDeflECC: 0
  - WrSpeedFact: 0
  - MaxWrBlockLen: 9
  - WriteBlockPaPartial: 0
  - Reserved3: 0
  - ContentProtectAppli: 0
  - FileFormatGrouop: 0
  - CopyFlag: 0
  - PermWrProtect: 0
  - TempWrProtect: 0
  - FileFormat: 0
  - ECC: 0
  - msd_CRC: 0x00
  - Reserved4: 1
  --------------------
  
  Reading Root Directory
  ======================
  Retrieving SD Card informations - please wait!
  SD Card: '': 58 of 66 MB free
  [......a] 01/01/-20  00:00:00 AM     2100258 MBCV_B1.V2
  [......a] 01/01/-20  00:00:00 AM     2100258 MBCV_B2.V2
  [......a] 01/01/-20  00:00:00 AM     2100258 MBCV_B3.V2
  [......a] 01/01/-20  00:00:00 AM     2100258 MBCV_B4.V2
  [......a] 01/01/-20  00:00:00 AM     6206 MBCV_HW.CV2
  [......a] 00/00/-20  00:00:00 AM     9110 DEFAULT.CV2
  done.
  task=MIDI_Hooks size=1500 used=940 free=560
  task=Hooks size=1500 used=596 free=904
  task=1mS size=1500 used=116 free=1384
  task=1mS_LP size=1500 used=612 free=888
  task=1mS_LP2 size=1500 used=660 free=840
  task=1mS_SD size=1500 used=796 free=704
  task=uIP size=1500 used=340 free=1160
  heap size=13312 free=24 min_free=24
  #end ok
  ok      stack: 7 tasks with valid values and at least 128 bytes free, heap
  ok      ai button and ai enc list the names
  ok      wrong parameters are rejected: 16 of 16
  ok      no output line is longer than 99 characters: 79
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIOS32' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (MIDIboxCV V2.001)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
  ok      query after the upload: the core runs 'MIDIboxCV V2.001'
Terminal output of 'help' (39 lines):
  | Welcome to MIDIboxCV V2.001!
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
  |   !<...>                            directly send string to ESP8266
  |   esp8266 baudrate <baudrate>       changes the baudrate used by the MIOS32 core (current: 115200)
  |   set midimon <on|off>:             enables/disables the MIDI monitor
  |   set midimon_filter <on|off>:      enables/disables MIDI monitor filters
  |   set midimon_tempo <on|off>:       enables/disables the tempo display
  |   router:                           print MIDI router info
  |   set router <node> <in-port> <off|channel|all> <out-port> <off|channel|all>: change router setting
  |   set mclk_in  <in-port>  <on|off>: change MIDI IN Clock setting
  |   set mclk_out <out-port> <on|off>: change MIDI OUT Clock setting
  |   set dout <pin> <0|1>:             directly sets DOUT (all or 0..255) to given level (1 or 0)
  |   set update_rate <1..20>:          sets update rate of sound engine (factor*500 Hz), current: 5
  |   testaoutpin:    type this command to get further informations about this testmode.
  |   caliaout:       type this command to get further informations about this testmode.
  |   testlcdpin:     type this command to get further informations about this testmode.
  |   save <name>:                      stores current config on SD Card
  |   load <name>:                      restores config from SD Card
  |   show:                             shows the current configuration file
  |   nrpn:                             shows the current NRPN parameters
  |   msd <on|off>:                     enables Mass Storage Device driver
  |   ai:                               commands for AI assistants, scripts and tests
  |   reset:                            resets the MIDIbox (!)
  |   help:                             this page
  |   exit:                             (telnet only) exits the terminal
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to MIDIboxCV V2.001!'
  ok      help: 36 commands listed, from 'system' to 'help'
  ok      SD card is checked and missing files are created (4 s)
Terminal output of 'sdcard' (card data only, without serial number):
  | SD Card Informations
  | ====================
  | --------------------
  | CID:
  | - ManufacturerID:
  | - OEM AppliID:
  | - ProdName: SD04G
  | - ProdRev: 48
  | - Reserved1: 129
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
  | ... root directory: 270 entries
  ok      sdcard: card registers shown (CID and CSD)
  ok      query: the core still answers after sdcard
```

</details>

<details><summary>Output of <code>device/remote</code>: passed</summary>

```text
  ok      the core runs 'MIDIboxCV V2.001'
  ok      each of the 146 commands is answered with ok: 146
  ok      94 buttons and encoders are executed without timeout
  | task=MIDI_Hooks size=1500 used=932 free=568
  | task=Hooks size=1500 used=492 free=1008
  | task=1mS size=1500 used=116 free=1384
  | task=1mS_LP size=1500 used=636 free=864
  | task=1mS_LP2 size=1500 used=660 free=840
  | task=1mS_SD size=1500 used=812 free=688
  | task=uIP size=1500 used=444 free=1056
  | heap size=13312 free=24 min_free=24
  ok      free stack of each task at least 128 bytes, free heap
  ok      SD card: same files before and after the test (270 entries)
  ok      main page is displayed: |DEFAULT  A001  [CV1]|
  ok      cv3: CV3 is selected
  ok      soft3, soft2: next and previous patch
  ok      soft1: stop and start
  ok      shift: page for panic, encoder bank and mass storage
  ok      soft4, encoder, soft1: menu, next page, page selected
  ok      exit (2 times): main page again
```

</details>

## Findings

- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 1 of 7 tasks (up to 105 %); LPC1769 1 of 7 tasks (up to 105 %); STM32F103 1 of 7 tasks (up to 105 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 102, LPC1769 71, STM32F103 71.

![Memory consumption](memory.svg)

From the code review (AI, commit `bd41c6f5`):

- The sound engine runs in a timer interrupt (`CV_TIMER_SE_Update()` in `src/app.cpp`): functions that change notes or voices need a short critical section, but the SD card must never be accessed in one (`virtual/boot`). Values that depend on the update rate have to be calculated again when it changes (`virtual/engine`).
- Lock order of all tasks: LCD, SD card, MIDI OUT, uIP, MIDI IN, J16 (`src/tasks.h`). It differs from MIDIbox NG and SEQ V4; every task has to take MIDI OUT before it sends (`virtual/midiout`).
- The FreeRTOS heap is completely used by the seven task stacks and the mutexes: another task, mutex or a larger stack needs a larger heap. The measured stack use is far below the static estimates, which add up rare worst cases.
- Known limits: the SysEx patch dump isn't implemented (use the NRPN dump), the matrix row M16 can't be used while functions are unassigned in `MBCV_HW.CV2`, no USB mass storage on the STM32F407.
- The virtual tests (Renode, STM32F407 only) cover boot, clock, patches, ports, encoders, MIDI OUT and the remote control. Not covered: the voltages at the AOUT module, sound of arpeggiator, sequencer, LFOs and envelopes, scopes, RGB LEDs, Ethernet and OSC; the OSC locks are taken over from MIDIO128 V3, where they're tested.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and tasks**: `src/app.cpp` connects the MIOS32 hooks to the modules and runs the timer interrupt of the sound engine; `src/tasks.c` creates four tasks and the mutexes, and runs the USB mass storage mode.
- **Sound engine** (`src/components/`, C++): `MbCvEnvironment` holds eight `MbCv` channels, clock, scopes and the patch; a channel consists of `MbCvMidiVoice`, `MbCvVoice`, `MbCvArp`, `MbCvSeqBassline`, `MbCvLfo`, `MbCvEnv`, `MbCvEnvMulti` and a modulation matrix (`MbCvMod`).
- **Parameters**: everything is accessed by NRPN numbers (`setNRPN()`, `getNRPN()` of `MbCvEnvironment`): patches, encoders, menu, MIDI, OSC and the Lemur template in `lemur/`.
- **Outputs**: `mbcv_map.cpp` maps the channels to the AOUT module (`modules/aout`) and the gates and clocks to shift registers.
- **Control surface**: `mbcv_button.cpp` (buttons, matrix, keyboard), `mbcv_lre.cpp` (32 encoders with LED rings, 8 banks), `mbcv_rgb.cpp` (WS2812 LEDs), menu in `scs_config.cpp` (`modules/scs`).
- **Files**: `mbcv_file_b.cpp` (four patch banks), `mbcv_file_p.cpp` (global configuration), `mbcv_file_hw.cpp` (pins, `MBCV_HW.CV2`); examples in `hwcfg/`.
- **Remote access**: MIOS terminal in `terminal.cpp`, commands `ai ...` for tests in `terminal_ai.cpp`, SysEx in `mbcv_sysex.cpp`, Ethernet and OSC with `modules/uip_task_standard`.

| Task | Priority | Job |
|---|---|---|
| timer interrupt | above all tasks | sound engine, CV, gate and clock outputs |
| `TASK_Hooks` | MIOS32 | buttons, matrix, encoders |
| `TASK_MIDI_Hooks` | MIOS32 | MIDI IN, NRPN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | +3 | synchronized patch changes |
| `TASK_Period_1mS_LP` | +2 | menu, display, LED rings, MIDI monitor |
| `TASK_Period_1mS_SD` | +2 | SD card check, missing files, USB mass storage |
| `TASK_Period_1mS_LP2` | +1 | scopes |
| uIP task | +3 | Ethernet, OSC |
