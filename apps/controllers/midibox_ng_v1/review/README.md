# MIDIbox NG - Review

A MIDI controller of the MIDIbox platform that is configured with text files on an SD card instead of programming: buttons, encoders, pots, faders, keyboards, LEDs, displays and CV outputs are linked with MIDI and OSC events; it runs on the STM32F407, LPC1769 and STM32F103 core modules.

Measured 2027-01-02, commit `deffbeab` + uncommitted changes (`make gen_review`) · ⚠️ AI part 2027-01-01, commit `d47e15d1`: **2 newer commit(s), may be outdated** (`make gen_review_all`)

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 10s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline | 7s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | boots with an empty SD card: default files, terminal, button, LED, MIDI IN and OUT | 14s, 11 of 11 checks ok |
| ✅ passed | `virtual/patch` | loads a patch with labels and script: encoder, buttons, LEDs, LCD, script | 13s, 12 of 12 checks ok |
| ✅ passed | `virtual/locks` | terminal command while the SD card is loaded: no deadlock (NG-TODO-1) | 11s, 4 of 4 checks ok |
| ✅ passed | `virtual/notes` | notes received while patches are loaded by a script: no deadlock, nothing lost (NG-TODO-1) | 27s, 5 of 5 checks ok |
| ✅ passed | `virtual/locks_lcd` | terminal command while a script updates the LCD: no deadlock (NG-TODO-3) | 35s, 3 of 3 checks ok |
| ✅ passed | `virtual/locks_snapshot` | terminal command while the menu stores a snapshot: waits for the SD card (NG-TODO-4) | 13s, 4 of 4 checks ok |
| ✅ passed | `virtual/locks_msd` | USB mass storage is enabled during an access to the SD card: no deadlock (NG-TODO-11) | 16s, 3 of 3 checks ok |
| ✅ passed | `virtual/menu_redraw` | a patch is loaded while the menu is open: the menu is still displayed (NG-TODO-3) | 12s, 4 of 4 checks ok |
| ✅ passed | `virtual/sysex_ack` | SysEx acknowledges of MIOS32 aren't mixed with the MIDI events of a script (MIOS32-TODO-8) | 15s, 4 of 4 checks ok |
| ✅ passed | `virtual/forward` | nested forwards through radio groups: order of the MIDI events, stack use (NG-TODO-5) | 11s, 5 of 5 checks ok |
| ✅ passed | `virtual/files` | labels, snapshots and LOAD while a file is read (NG-TODO-7, 8) | 17s, 12 of 12 checks ok |
| ✅ passed | `virtual/upload` | file upload of MIOS Studio, also if other files are opened meanwhile (MIOS32-TODO-5) | 15s, 5 of 5 checks ok |
| ✅ passed | `virtual/sections` | script sections which start other sections, LOAD: order, endless scripts, stack use (NG-TODO-2) | 16s, 15 of 15 checks ok |
| ✅ passed | `virtual/values` | values in scripts: SysEx variables, PitchBend, NRPN, large and invalid values (NG-TODO-9) | 23s, 15 of 15 checks ok |
| ✅ passed | `virtual/errors` | script with wrong lines: they are reported and skipped, all others are executed (NG-TODO-6) | 18s, 13 of 13 checks ok |
| ✅ passed | `virtual/params` | parameters as documented: router channels, quotes, Start/Stop/Cont/Clock, conditions, DecSnapshot, MIDI clock settings (NG-TODO-12..18) | 27s, 38 of 38 checks ok |
| ✅ passed | `virtual/matrix` | two button matrices played at the same time: nothing lost, no wrong events | 20s, 7 of 7 checks ok |
| ✅ passed | `virtual/ai_remote` | terminal commands ai button, enc, lcd, stack: same effect and same display as by hand | 19s, 24 of 24 checks ok |
| ✅ passed | `device/boot` | upload to a MIDIbox, boot message, terminal help and sdcard | 27s, 9 of 9 checks ok |
| ✅ passed | `device/remote` | menu operated with ai button, enc, lcd; free stacks and heap, SD card unchanged | 13s, 10 of 10 checks ok |

22 expected · 22 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_ng_v1            for MBHP_CORE_STM32F4  ... ok
Building midibox_ng_v1            for MBHP_CORE_LPC17    ... ok
Building midibox_ng_v1            for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_ng_v1            MBHP_CORE_STM32F4   340.2K/1024.0K   683.8K   112.7K/128.0K    15.3K   12.0K/64.0K       0       0     60/60
midibox_ng_v1            MBHP_CORE_LPC17      266.6K/512.0K   245.4K     31.9K/32.0K     0.1K   31.2K/32.0K       0       0     23/23
midibox_ng_v1            MBHP_CORE_STM32      276.5K/512.0K   235.5K     62.5K/64.0K     1.5K             -       0       0     21/21

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_ng_v1            MBHP_CORE_STM32F4  TASK_Hooks                 2792   2400  116%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MBNG_DIN_NotifyToggle>MBNG_EVENT_NotifySendValue>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32F4  TASK_MIDI_Hooks            2936   2400  122%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>MBNG_MF_MIDI_NotifyPackage>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32F4  UIP_TASK_Handler            992   2400   41%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_ng_v1            MBHP_CORE_STM32F4  prvIdleTask                2620   2400  109%  vApplicationIdleHook>APP_Background>MBNG_FILE_R_CheckRequest>MBNG_FILE_R_Read>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_LPC17    TASK_Hooks                 2320   2048  113%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MBNG_DIN_NotifyToggle>MBNG_EVENT_NotifySendValue>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_LPC17    TASK_MIDI_Hooks            2464   2048  120%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>MBNG_MF_MIDI_NotifyPackage>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_LPC17    UIP_TASK_Handler            940   2048   45%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendDebugStringBody>...
midibox_ng_v1            MBHP_CORE_LPC17    prvIdleTask                2708   2048  132%  vApplicationIdleHook>APP_Background>MBNG_FILE_R_CheckRequest>MBNG_FILE_R_Read>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_STM32    TASK_Hooks                 2320   2400   96%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>MBNG_DIN_NotifyToggle>MBNG_EVENT_NotifySendValue>...  <-- WARNING
midibox_ng_v1            MBHP_CORE_STM32    TASK_MIDI_Hooks            2456   2400  102%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>MBNG_MF_MIDI_NotifyPackage>...  (accepted worst case)
midibox_ng_v1            MBHP_CORE_STM32    UIP_TASK_Handler            992   2400   41%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_ng_v1            MBHP_CORE_STM32    prvIdleTask                2708   2400  112%  vApplicationIdleHook>APP_Background>MBNG_FILE_R_CheckRequest>MBNG_FILE_R_Read>...  (accepted worst case)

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
Terminal output (150 lines), excerpt:
  | Welcome to MIDIbox NG V1.038!
  |   system:                           print system info
  |   help:                             this page
  | Application: MIDIbox NG V1.038
  | Event Pool Number of Items: 198
  | Event Pool Allocation: 8636 of 65536 bytes (13%)
  | [......a] 00/00/-20  00:00:00 AM     43760 DEFAULT.NGC
  | [......a] 00/00/-20  00:00:00 AM     584 DEFAULT.NGL
  | [......a] 00/00/-20  00:00:00 AM     251 DEFAULT.BIN
  | [......a] 00/00/-20  00:00:00 AM     520 DEFAULT.NGS
  | [......a] 00/00/-20  00:00:00 AM     3124 DEFAULT.NGK
  ok      terminal: 'help' answers with 'Welcome to MIDIbox NG'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      terminal: 'system' shows the event pool of the default configuration (198 items)
  ok      SD card: default files .NGC .NGL .NGS .NGK created (missing: none)
  ok      SD card: never accessed with interrupts switched off (301 commands, 0 with interrupts off)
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
  | Print '@(1:25:2)a@b@@c'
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
  |   ai help:                          commands for AI assistants, scripts and tests
  |   reset:                            resets the MIDIbox (!)
  |   help:                             this page
  |   exit:                             (telnet only) exits the terminal
LCD at the end:
  | Enc   4 TEST                            
  | Script started          a@b@c           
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
  ok      LCD text with '@' is printed ('a@b@c')
  ok      terminal: 'help' is answered afterwards
```

</details>

<details><summary>Output of <code>virtual/locks</code>: passed</summary>

```text
loading started at 1514.881 ms, line end of 'sdcard' sent at 1599 ms, first motorfader value at 1784.982 ms
  ok      line end of 'sdcard' sent while the files were loaded
  ok      loading isn't blocked: all 8 motorfader values sent (8)
  ok      'sdcard' is answered: DEFAULT.NGS in the directory
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/notes</code>: passed</summary>

```text
180 notes sent back, 180 forwarded as CC; NGN1 loaded 5 times, NGN2 5 times
  ok      each patch is loaded at least 4 times while the notes are received
  ok      all 180 notes are sent back in the same order
  ok      all 180 notes are forwarded by the EVENT_RECEIVER
  ok      no error messages
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/locks_lcd</code>: passed</summary>

```text
LCD at the end:
  | Script finished 65 66 67 68 69 70 71 N  
  |  72 73 74 75 76 77 78 79 80 81 82 83    
  ok      'lcd' commands executed while the script updates the LCD (38)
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
storing started at 4815.049 ms, line end of 'sdcard' sent at 4818 ms, stored at 5058 ms
  ok      'sdcard' was sent while the snapshot is stored
  ok      'sdcard' waits until the snapshot is stored: DEFAULT.NGS has 884 bytes
  ok      menu: 'Snapshot 0 stored!'
  ok      menu: 'Snapshot 0 restored!'
```

</details>

<details><summary>Output of <code>virtual/locks_msd</code>: passed</summary>

```text
  ok      'msd on' interrupts an access to the SD card
  ok      'sdcard' is answered afterwards: DEFAULT.NGC in the directory
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/menu_redraw</code>: passed</summary>

```text
main page:
  | MIDIbox NG V1.038                       
  | (C) 2026 T.Klose                        
menu:
  | Config: DEFAULT    *                    
  | Var. .NGR Snap Rout                     
menu after loading:
  | Config: DEFAULT    *                    
  | Var. .NGR Snap Rout                     
main page again:
  |                                         
  |                                         
  ok      the menu is displayed: 'Config: DEFAULT'
  ok      loading the patch has cleared the LCD
  ok      the menu is displayed completely after loading
  ok      the main page doesn't show the menu any more
```

</details>

<details><summary>Output of <code>virtual/sysex_ack</code>: passed</summary>

```text
2220 complete SysEx messages of the script, 83 acknowledges (82 of them while the script sends), 0 errors
  ok      pings arrive while the script sends SysEx messages
  ok      no SysEx message is mixed with other data
  ok      the script has ended: 2220 of 2220 messages
  ok      terminal: 'help' is answered afterwards
```

</details>

<details><summary>Output of <code>virtual/forward</code>: passed</summary>

```text
MIDI OUT1: fc b1 0b 64 0b 64 15 64 0c 64 0c 64 16 64 0d 64 0d 64 17 64 0e 64 0e 64 18 64 0f 64 0f 64 19 64 b2 1f 50 21 50 22 05 20 50 b3 29 20 2b 20 2a 60
Stack of the MIDI task: 712 bytes used
  ok      5 forwards through radio groups: order of the MIDI events, 6th forward ignored
  ok      elements with the same hw_id: forwards of the first element before the second one
  ok      stop_on_match: following element skipped if the condition matches
  ok      terminal: 'help' is answered afterwards
  ok      stack of the MIDI task: not more than 1000 bytes
```

</details>

<details><summary>Output of <code>virtual/files</code>: passed</summary>

```text
Terminal output:
  | [MBNG_FILE_C] Event Pool Number of Items: 9
  | [MBNG_FILE_C] Event Pool Allocation: 326 of 65536 bytes (0%)
  | [MBNG_FILE_L] DEFAULT.NGL hasn't been changed; reading labels from existing DEFAULT.BIN file.
  | [MBNG_FILE_L] 2 labels found in /DEFAULT.BIN file
  | [MBNG_FILE_S] snapshot #0 not stored in /DEFAULT.NGS yet
  | Patch 'DEFAULT' loaded from SD Card!
  | Executed command with ^section==0 ^value==0
  | [MBNG_FILE_C] Event Pool Number of Items: 1
  | [MBNG_FILE_C] Event Pool Allocation: 34 of 65536 bytes (0%)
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
LCD after 'load DEFAULT':
  | AAA                                     
  | BBB                                     
MIDI OUT1: label=AAA label=BBB b1:1:1 b0:1:11 b0:1:11 b0:4:44 b0:4:44 label=BBB b0:5:55 b0:5:55 b0:1:0 b0:1:0 b0:4:0 b0:4:0 label=BBB b0:5:0 b0:5:0 b1:2:2 label=AAA b0:1:11 label=AAA label=BBB b0:4:44 label=BBB b0:5:55 b0:1:11 b0:4:44 label=BBB b0:5:55 b1:3:3 b1:4:4 b1:12:12 b2:12:127 b1:12:12
Stack of the background task: 1600 bytes used
  ok      'load DEFAULT': both labels of the .BIN file are on the LCD
  ok      section 1: both labels are sent, then the next command is executed
  ok      section 2: the commands behind 'exec_meta SaveSnapshot' are executed
  ok      section 3: the snapshot restores all values, also behind the element with a label
  ok      each section is executed once
  ok      section 4: commands behind LOAD aren't executed
  ok      section 4: the script of PATCH_12 is started
  ok      section 4: the button of PATCH_12 works
  ok      terminal: 'ngr LOAD PATCH_12' loads this patch and starts its script
  ok      no error messages
  ok      terminal: 'help' is answered afterwards
  ok      stack of the background task: not more than 1800 bytes
```

</details>

<details><summary>Output of <code>virtual/upload</code>: passed</summary>

```text
Terminal output:
  | ERROR: failed to load patch 'MISSING' on SD Card (status -5)!
  | ERROR: failed to load patch 'MISSING' on SD Card (status -5)!
  | [FILE] FAILURE: tried to open file '/FILE2.NGC' for writing, but previous file hasn't been closed!
  | [MBNG_FILE_C] Failed to open/create config file, status: -12
  | ERROR: failed to store patch 'FILE2' on SD Card (status -12)!
  | Welcome to MIDIbox NG V1.038!
  | Following commands are available:
Answers to the file browser: W00000000 W00000020 W# R64 r00000000 3031323334353637383920666972737420626C6F636B206F662066696C652031 r00000020 30313233343536373839207365636F6E64206F6E65206F662066696C6520312E W00000000 W00000020 W- W- W00000000 W# R32 r00000000 3031323334353637383920666972737420626C6F636B206F662066696C652031
  ok      file 1: upload finished
  ok      file 1: on the SD card with the right content
  ok      file 2: error reported for each block after the file was closed
  ok      file 3: uploaded with the right content
  ok      terminal: 'help' is answered afterwards
```

</details>

<details><summary>Output of <code>virtual/sections</code>: passed</summary>

```text
Terminal output:
  | .NGR value set to 1
  | .NGR value set to 2
  | .NGR value set to 3
  | [MBNG_FILE_R_Exec] ERROR: script stopped, since its sections start each other endlessly!
  | .NGR value set to 4
  | [MBNG_FILE_R_Exec] ERROR: section 22 ignored, the script already requested 8 sections!
  | .NGR value set to 5
  | [MBNG_FILE_S] loading snapshot #0 from /DEFAULT.NGS
  | [MBNG_FILE_R_Exec] ERROR: section 31 ignored, the script already requested 8 sections!
  | [MBNG_FILE_R_Exec] ERROR: section 32 ignored, the script already requested 8 sections!
  | [MBNG_FILE_R_Exec] ERROR: section 32 ignored, the script already requested 8 sections!
  | [MBNG_FILE_R_Exec] ERROR: section 32 ignored, the script already requested 8 sections!
  | [MBNG_FILE_R_Exec] ERROR: section 32 ignored, the script already requested 8 sections!
  | .NGR value set to 6
  | .NGR value set to 7
  | .NGR value set to 1
  | .NGR value set to 31
  | [MBNG_FILE_C] Event Pool Number of Items: 1
  | [MBNG_FILE_C] Event Pool Allocation: 38 of 65536 bytes (0%)
  | [MBNG_FILE_L] new TEST2.BIN file has been successfully created.
  | [MBNG_FILE_L] 1 labels found in /TEST2.BIN file
  | .NGR value set to 32
  | Welcome to MIDIbox NG V1.038!
  | Following commands are available:
CC events per step:
  | 1:1 1:2 1:127 11:5 12:6
  | 2:1 2:2 13:7
  | 3:1 21:1
  | 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1 4:1
  | 22:1 22:2 22:3 22:4 22:5 22:6 22:7 22:8
  | 6:1 label=Label label=Label label=Label 6:2 label=Label label=Label label=Label label=Label label=Label label=Label label=Label label=Label
  | 7:1 7:1 7:1 7:1 7:1
  | 7:1 1:1 1:2 1:127 11:5 12:6
  | label=Label
  | 32:1 33:1 34:1 100:1
Used stack:
  | uIP 344
  | Hooks 280
  | MIDI_Hooks 2160
  | IDLE 904
  ok      started sections are executed afterwards, with their values
  ok      section with delay is finished before the started section
  ok      nothing is executed behind EXIT
  ok      endless script: stopped after 32 sections
  ok      more than 8 started sections: the 9th is reported and ignored
  ok      snapshot loaded by a script: the script is executed once
  ok      section which starts itself with a delay: continues until another section is started
  ok      5 forwards through radio groups, script, SysEx with label
  ok      5 forwards, 3 sections, LOAD: new patch loaded, its script executed
  ok      terminal: 'help' is answered afterwards
  ok      4 tasks found
  ok      stack of uIP: 344 bytes used, not more than 2200
  ok      stack of Hooks: 280 bytes used, not more than 2200
  ok      stack of MIDI_Hooks: 2160 bytes used, not more than 2200
  ok      stack of IDLE: 904 bytes used, not more than 2200
```

</details>

<details><summary>Output of <code>virtual/values</code>: passed</summary>

```text
Terminal output:
  | [MBNG_FILE_C] Event Pool Number of Items: 1
  | [MBNG_FILE_C] Event Pool Allocation: 34 of 65536 bytes (0%)
  | [MBNG_FILE_L] DEFAULT.NGL hasn't been changed; reading labels from existing DEFAULT.BIN file.
  | [MBNG_FILE_L] 8 labels found in /DEFAULT.BIN file
  | [MBNG_FILE_S] snapshot #0 not stored in /DEFAULT.NGS yet
  | Patch 'DEFAULT' loaded from SD Card!
  | .NGR value set to 0
  | Executing DEFAULT.NGR with ^section==1 ^value==0
  | .NGR value set to 0
  | Executing DEFAULT.NGR with ^section==2 ^value==0
  | .NGR value set to 0
  | Executing DEFAULT.NGR with ^section==3 ^value==0
  | .NGR value set to 0
  | Executing DEFAULT.NGR with ^section==4 ^value==0
  | .NGR value set to 0
  | Executing DEFAULT.NGR with ^section==5 ^value==0
  | [MBNG_FILE_R_Exec] ERROR: command ignored in section 5: value -5 not in 0..65535!
  | [MBNG_FILE_R_Exec] ERROR: command ignored in section 5: value 100000 not in 0..65535!
  | [MBNG_FILE_R_Exec] ERROR: command ignored in section 5: value 500 not in 0..255!
  | [MBNG_FILE_R_Exec] ERROR: command ignored in section 5: value 100000 not in 0..65535!
  | .NGR value set to -5
  | Executing DEFAULT.NGR with ^section==6 ^value==-5
  | [MBNG_FILE_C] Event Pool Number of Items: 1
  | [MBNG_FILE_C] Event Pool Allocation: 34 of 65536 bytes (0%)
  | Patch 'NOTOKEN' loaded from SD Card!
  | .NGR value set to 0
  | Executing NOTOKEN.NGR with ^section==1 ^value==0
  | NOTOKEN.NGR with ^section==1 ^value==0 processed.
  | .NGR value set to 0
  | Executing NOTOKEN.NGR with ^section==2 ^value==0
  | NOTOKEN.NGR with ^section==2 ^value==0 processed.
  | .NGR value set to 0
  | Executing NOTOKEN.NGR with ^section==3 ^value==0
  | NOTOKEN.NGR with ^section==3 ^value==0 processed.
  | .NGR value set to 0
  | Executing NOTOKEN.NGR with ^section==4 ^value==0
  | .NGR value set to 0
  | Executing NOTOKEN.NGR with ^section==5 ^value==0
  | [MBNG_FILE_R:38] ERROR: invalid delay value in 'SEND_SEQ' command (expecting 0..65535)!
  | [MBNG_FILE_R:39] ERROR: invalid length value in 'SEND_SEQ' command (expecting 0..65535)!
  | [MBNG_FILE_R:40] ERROR: invalid SysEx value '[^section' in command 'SEND', expecting 0..255 (0x00..0xff)
  | [MBNG_FILE_R:41] ERROR: invalid value in 'DELAY_MS [^section' command (expecting 0..65535)!
  | NOTOKEN.NGR with ^section==5 ^value==0 processed.
  | .NGR value set to -5
  | Executing NOTOKEN.NGR with ^section==6 ^value==-5
  | NOTOKEN.NGR with ^section==6 ^value==-5 processed.
  | Welcome to MIDIbox NG V1.038!
  | Following commands are available:
  ok      with tokens (STM32F4): SysEx variables: sent once, checksum, string
  ok      with tokens (STM32F4): SysEx: value and missing label
  ok      with tokens (STM32F4): PitchBend and NRPN with values larger than 255
  ok      with tokens (STM32F4): DELAY_MS 40000: second event not sent immediately
  ok      with tokens (STM32F4): results out of range: events skipped
  ok      with tokens (STM32F4): negative numbers
  ok      without tokens (like LPC17): SysEx variables: sent once, checksum, string
  ok      without tokens (like LPC17): SysEx: value and missing label
  ok      without tokens (like LPC17): PitchBend and NRPN with values larger than 255
  ok      without tokens (like LPC17): DELAY_MS 40000: second event not sent immediately
  ok      without tokens (like LPC17): results out of range: events skipped
  ok      without tokens (like LPC17): negative numbers
  ok      no line reported as wrong while loading
  ok      with tokens: the 4 commands with a value out of range are reported (4)
  ok      terminal: 'help' is answered afterwards
```

</details>

<details><summary>Output of <code>virtual/errors</code>: passed</summary>

```text
Terminal output:
  | [MBNG_FILE_C] Event Pool Number of Items: 1
  | [MBNG_FILE_C] Event Pool Allocation: 34 of 65536 bytes (0%)
  | [MBNG_FILE_L] DEFAULT.NGL hasn't been changed; reading labels from existing DEFAULT.BIN file.
  | [MBNG_FILE_L] 8 labels found in /DEFAULT.BIN file
  | [MBNG_FILE_S] snapshot #0 not stored in /DEFAULT.NGS yet
  | Patch 'DEFAULT' loaded from SD Card!
  | [MBNG_FILE_R:7] ERROR: invalid value for 'CC' event in 'SEND' command!
  | [MBNG_FILE_R:10] ERROR: invalid right side operand ' ' in 'set' command!
  | [MBNG_FILE_R:10] ERROR: invalid value in 'set SENDER [5' command (expecting -16384..16383!
  | [MBNG_FILE_R:13] ERROR: invalid (optional) value for meta type SetSnapshot
  | [MBNG_FILE_R:16] ERROR: invalid value in 'DELAY_MS abc' command (expecting 0..65535)!
  | [MBNG_FILE_R:19] ERROR: invalid length value in 'SEND_SEQ' command (expecting 0..65535)!
  | [MBNG_FILE_R:22] ERROR: invalid RGB format in 'set_rgb SENDER' command!
  | [MBNG_FILE_R:27] ERROR: invalid or unsupported condition '=' in 'if' command!
  | [MBNG_FILE_R:41] ERROR: invalid right side operand ' ' in 'elseif' command!
  | [MBNG_FILE_R:41] ERROR: invalid right value '[4' in 'elseif' command!
  | [MBNG_FILE_R:52] ERROR: no program code allowed in the same line as ELSE!
  | [MBNG_FILE_R:54] ERROR: no program code allowed in the same line as ENDIF!
  | Executing DEFAULT.NGR with ^section==1 ^value==0
  | Executing DEFAULT.NGR with ^section==2 ^value==0
  | Executing DEFAULT.NGR with ^section==3 ^value==0
  | Executing DEFAULT.NGR with ^section==4 ^value==0
  | Executing DEFAULT.NGR with ^section==5 ^value==0
  | DEFAULT.NGR with ^section==5 ^value==0 processed.
  | [MBNG_FILE_C] Event Pool Number of Items: 1
  | [MBNG_FILE_C] Event Pool Allocation: 34 of 65536 bytes (0%)
  | Patch 'NOTOKEN' loaded from SD Card!
  | [MBNG_FILE_R:27] ERROR: invalid or unsupported condition '=' in 'if' command!
  | [MBNG_FILE_R:41] ERROR: invalid right side operand ' ' in 'elseif' command!
  | [MBNG_FILE_R:41] ERROR: invalid right value '[4' in 'elseif' command!
  | [MBNG_FILE_R:52] ERROR: no program code allowed in the same line as ELSE!
  | [MBNG_FILE_R:54] ERROR: no program code allowed in the same line as ENDIF!
  | Executing NOTOKEN.NGR with ^section==1 ^value==0
  | [MBNG_FILE_R:7] ERROR: invalid value for 'CC' event in 'SEND' command!
  | [MBNG_FILE_R:10] ERROR: invalid right side operand ' ' in 'set' command!
  | [MBNG_FILE_R:10] ERROR: invalid value in 'set SENDER [5' command (expecting -16384..16383!
  | [MBNG_FILE_R:13] ERROR: invalid (optional) value for meta type SetSnapshot
  | [MBNG_FILE_R:16] ERROR: invalid value in 'DELAY_MS abc' command (expecting 0..65535)!
  | [MBNG_FILE_R:19] ERROR: invalid length value in 'SEND_SEQ' command (expecting 0..65535)!
  | [MBNG_FILE_R:22] ERROR: invalid RGB format in 'set_rgb SENDER' command!
  | [MBNG_FILE_R:27] ERROR: invalid or unsupported condition '=' in 'if' command!
  | [MBNG_FILE_R:41] ERROR: invalid right side operand ' ' in 'elseif' command!
  | [MBNG_FILE_R:41] ERROR: invalid right value '[4' in 'elseif' command!
  | [MBNG_FILE_R:52] ERROR: no program code allowed in the same line as ELSE!
  | [MBNG_FILE_R:54] ERROR: no program code allowed in the same line as ENDIF!
  | NOTOKEN.NGR with ^section==1 ^value==0 processed.
  | Executing NOTOKEN.NGR with ^section==2 ^value==0
  | [MBNG_FILE_R:27] ERROR: invalid or unsupported condition '=' in 'if' command!
  | [MBNG_FILE_R:41] ERROR: invalid right side operand ' ' in 'elseif' command!
  | [MBNG_FILE_R:41] ERROR: invalid right value '[4' in 'elseif' command!
  | [MBNG_FILE_R:52] ERROR: no program code allowed in the same line as ELSE!
  | [MBNG_FILE_R:54] ERROR: no program code allowed in the same line as ENDIF!
  | NOTOKEN.NGR with ^section==2 ^value==0 processed.
  | Executing NOTOKEN.NGR with ^section==3 ^value==0
  | [MBNG_FILE_R:27] ERROR: invalid or unsupported condition '=' in 'if' command!
  | [MBNG_FILE_R:52] ERROR: no program code allowed in the same line as ELSE!
  | [MBNG_FILE_R:54] ERROR: no program code allowed in the same line as ENDIF!
  | NOTOKEN.NGR with ^section==3 ^value==0 processed.
  | Executing NOTOKEN.NGR with ^section==4 ^value==0
  | [MBNG_FILE_R:27] ERROR: invalid or unsupported condition '=' in 'if' command!
Sections and their CC events:
  | 1 1:1 1:2 1:3 1:4 1:5 1:6 1:7 4:3 9:1
  | 2 4:3 9:2
  | 3 3:1 4:3 9:3
  | 4 4:1 9:4
  | 5 4:3 5:1 5:2 5:3 9:5
  | 1 1:1 1:2 1:3 1:4 1:5 1:6 1:7 4:3 9:1
  | 2 4:3 9:2
  | 3 3:1 4:3 9:3
  | 4 4:1 9:4
  | 5 4:3 5:1 5:2 5:3 9:5
  ok      section 1 with tokens (STM32F4): 1:1 1:2 1:3 1:4 1:5 1:6 1:7 4:3 9:1
  ok      section 2 with tokens (STM32F4): 4:3 9:2
  ok      section 3 with tokens (STM32F4): 3:1 4:3 9:3
  ok      section 4 with tokens (STM32F4): 4:1 9:4
  ok      section 5 with tokens (STM32F4): 4:3 5:1 5:2 5:3 9:5
  ok      section 1 without tokens (like LPC17): 1:1 1:2 1:3 1:4 1:5 1:6 1:7 4:3 9:1
  ok      section 2 without tokens (like LPC17): 4:3 9:2
  ok      section 3 without tokens (like LPC17): 3:1 4:3 9:3
  ok      section 4 without tokens (like LPC17): 4:1 9:4
  ok      section 5 without tokens (like LPC17): 4:3 5:1 5:2 5:3 9:5
  ok      all 10 wrong lines reported with their line number while loading (missing: none)
  ok      no other lines reported while loading (reported: none)
  ok      terminal: 'help' is answered afterwards
```

</details>

<details><summary>Output of <code>virtual/params</code>: passed</summary>

```text
  | Patch 'PARAMS' loaded from SD Card!
  | Patch 'PARAMS2' stored on SD Card!
  | [MBNG_FILE_C:3] ERROR: invalid source channel for ROUTER n=1 ... src_chn=foo (0..17, Off or All)
  | [MBNG_FILE_C:4] ERROR: invalid source channel for ROUTER n=2 ... src_chn=18 (0..17, Off or All)
  | [MBNG_FILE_C:5] ERROR: invalid destination channel for ROUTER n=3 ... dst_chn=-1 (0..17, Off or All)
  | [MBNG_FILE_C:6] ERROR: invalid ain_sensor_mode in EVENT_AIN ... ain_sensor_mode=Foo
  | [MBNG_FILE_C:7] ERROR: invalid value in EVENT_RECEIVER ... if_equal=4096 (expect 0..4095)
  | [MBNG_FILE_C:8] ERROR: expecting valid value in EVENT_RECEIVER ... if_equal=BUTTON (0..4095)
  | [MBNG_FILE_C:9] ERROR: invalid value in EVENT_SENDER ... if_less=16383 (expect 0..4095)
  | Patch 'PARERR' loaded from SD Card!
  | Patch 'PARAMS2' loaded from SD Card!
  |   set kb <1|2> debug <on|off>:      enables/disables debug mode (not stored in EEPROM)
  ok      PARAMS: all lines accepted
  ok      PARAMS: label with single quotes on the LCD
  ok      PARAMS: label with double quotes on the LCD
  ok      PARAMS: label without quotes around it: label=a'b"c
  ok      PARAMS: router, channel names and numbers: 90:30:7f 94:31:7f 95:31:7f
  ok      PARAMS: Start sent once per press, both values forwarded: fa b0:1e:7f b0:1e:00
  ok      PARAMS: Stop, Cont (toggle, 2 times), Clock, Stop of the matrix: fc fb fb f8 fc
  ok      PARAMS: Start of a sender, received Cont forwarded as CC, not sent back: fa b0:20:00
  ok      PARAMS: if_equal=4095: b0:0a:7f
  ok      PARAMS: if_equal=BUTTON:1:4095, button released: fa b0:1e:7f
  ok      PARAMS: if_equal=BUTTON:1:4095, button pressed: b0:0b:01
  ok      PARAMS: BPM_Preset 87 on the LCD
  ok      PARAMS: BPM_Mode 2 (2)
  ok      PARAMS: ain_sensor_mode of AIN, AINSER and AIN: None None NoteOnOff 
  ok      PARAMS: DecSnapshot 2 -> 1, 0, 0: b0:06:01 b0:06:00 b0:06:00
  ok      stored and loaded again: label with single quotes on the LCD
  ok      stored and loaded again: label with double quotes on the LCD
  ok      stored and loaded again: label without quotes around it: label=a'b"c
  ok      stored and loaded again: router, channel names and numbers: 90:30:7f 94:31:7f 95:31:7f
  ok      stored and loaded again: Start sent once per press, both values forwarded: fa b0:1e:7f b0:1e:00
  ok      stored and loaded again: Stop, Cont (toggle, 2 times), Clock, Stop of the matrix: fc fb fb f8 fc
  ok      stored and loaded again: Start of a sender, received Cont forwarded as CC, not sent back: fa b0:20:00
  ok      stored and loaded again: if_equal=4095: b0:0a:7f
  ok      stored and loaded again: if_equal=BUTTON:1:4095, button released: fa b0:1e:7f
  ok      stored and loaded again: if_equal=BUTTON:1:4095, button pressed: b0:0b:01
  ok      stored and loaded again: BPM_Preset 87 on the LCD
  ok      stored and loaded again: BPM_Mode 2 (2)
  ok      stored and loaded again: ain_sensor_mode of AIN, AINSER and AIN: None None NoteOnOff 
  ok      stored and loaded again: DecSnapshot 2 -> 1, 0, 0: b0:06:01 b0:06:00 b0:06:00
  ok      PARERR: line 3 is rejected: invalid source channel
  ok      PARERR: line 4 is rejected: invalid source channel
  ok      PARERR: line 5 is rejected: invalid destination channel
  ok      PARERR: line 6 is rejected: invalid ain_sensor_mode
  ok      PARERR: line 7 is rejected: invalid value
  ok      PARERR: line 8 is rejected: expecting valid value
  ok      PARERR: line 9 is rejected: invalid value
  ok      PARERR: all other lines are accepted, also if_less=4095
  ok      terminal: 'help' is answered afterwards
```

</details>

<details><summary>Output of <code>virtual/matrix</code>: passed</summary>

```text
  ok      hold: held key of matrix 2: 2 events (expected: 2)
  ok      hold: 8 keys of matrix 1: 16 events (expected: 16)
  ok      play: 32 key presses of matrix 2 while matrix 1 changes permanently: 64 events (expected: 64)
  ok      play: keys of matrix 2 are reported after max. 10 ms (allowed: 20)
  ok      no contact is handled as normal button: 0 events
  ok      all 5 results available
  ok      the terminal still answers ('help')
```

</details>

<details><summary>Output of <code>virtual/ai_remote</code>: passed</summary>

```text
  ok      each command is answered: 44 of 44 replies
  ok      rejected before the SD card is checked
  ok      all buttons and encoders are executed without timeout: 16 (expected: 16)
  ok      button 1: note on and off, 2 times: 90247f 902400 90247f 902400 
  ok      button 64 (toggle): on, off, on: b1147f b11400 b1147f 
  ok      pin 43 of matrix 2: note on and off: 935a7f 935a00 
  ok      encoder 1: 5 up, 2 down: b01001 b01002 b01003 b01004 b01005 b01004 b01003 
  ok      executed in the same task as real buttons (Hooks MBNG_DIN_NotifyToggle: 10, IDLE SCS_DIN_NotifyToggle: 10, Hooks MBNG_MATRIX_NotifyToggle: 2, )
main:
  | AI TEST                                                                         
  |                                                                                 
  ok      main: same content as the display
lcd1:
  | AI TEST                                                                         
  |           Btn127                                                                
  ok      lcd1: same content as the display
lcd2:
  | AI TEST                                                                         
  | Enc  3    Btn  0                Tgl127                                          
  ok      lcd2: same content as the display
menu:
  | Config: DEFAULT    >                                                            
  | Var. .NGR Snap Rout             Tgl127                                          
  ok      menu: same content as the display
menu2:
  | Config: DEFAULT    ~                                                            
  | .NGR Snap Rout OSC              Tgl127                                          
  ok      menu2: same content as the display
shl:
  | Clk  BPM  DOUT MSD                                                              
  | PLAY Auto Off  ----             Tgl127                                          
  ok      shl: same content as the display
page:
  | Run  Sec. Val.                                                                  
  |        0    0                   Tgl127                                          
  ok      page: same content as the display
back:
  |                                                                                 
  | Enc  3    Btn  0                Tgl127                                          
  ok      back: same content as the display
  ok      main page: text and values of the patch
  ok      exit: the menu is open
  ok      soft1, shift and menu encoder change the menu
  ok      exit: main page again
  task=MIDI_Hooks size=2400 used=752 free=1648
  task=Hooks size=2400 used=648 free=1752
  task=uIP size=2400 used=344 free=2056
  task=IDLE size=2400 used=824 free=1576
  heap size=12288 free=1816 min_free=784
  #end ok
  ok      stack: 4 tasks with valid values, heap
  ok      ai button and ai enc list the names
  ok      wrong parameters are rejected: 15 of 15
  ok      no output line is longer than 99 characters: 87
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIOS32' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (MIDIbox NG V1.038)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
  ok      query after the upload: the core runs 'MIDIbox NG V1.038'
Terminal output of 'help' (75 lines):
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
  |   ai help:                          commands for AI assistants, scripts and tests
  |   reset:                            resets the MIDIbox (!)
  |   help:                             this page
  |   exit:                             (telnet only) exits the terminal
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to MIDIbox NG V1.038!'
  ok      help: 73 commands listed, from 'system' to 'help'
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
  | ... root directory: 270 entries
  ok      sdcard: card registers shown (CID and CSD)
  ok      query: the core still answers after sdcard
```

</details>

<details><summary>Output of <code>device/remote</code>: passed</summary>

```text
  ok      the core runs 'MIDIbox NG V1.038'
  ok      each of the 162 commands is answered with ok: 162
  ok      80 buttons and encoders are executed without timeout
  | task=MIDI_Hooks size=2400 used=1024 free=1376
  | task=Hooks size=2400 used=280 free=2120
  | task=uIP size=2400 used=416 free=1984
  | task=IDLE size=2400 used=800 free=1600
  | heap size=12288 free=1816 min_free=784
  ok      free stack of each task at least 128 bytes, free heap
  ok      SD card: same files before and after the test (270 entries)
  ok      main page is displayed
  ok      exit: the menu is open
  ok      encoder: the menu is scrolled
  ok      soft1: a page is selected
  ok      exit (2 times): menu, then main page again
```

</details>

## Findings

- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 100 % (0.1 KB free), RAMAHB 97 % (0.8 KB free); STM32F103: RAM 98 % (1.5 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 3 of 4 tasks (up to 122 %); LPC1769 3 of 4 tasks (up to 132 %); STM32F103 2 of 4 tasks (up to 113 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 60, LPC1769 23, STM32F103 21.

![Memory consumption](memory.svg)

From the code review (AI, commit `d47e15d1`):

- RAM is the limit on the smaller cores: the LPC1769 has practically nothing left in both RAM areas and the STM32F103 very little, so a new static buffer must be paid for elsewhere; the STM32F407 still has most of its CCM RAM free (no DMA access).
- Task stacks: scripts don't nest any more, and forwarding chains need less stack (NG-TODO-2, NG-TODO-5); the most demanding tested patches stay below the limit (`virtual/sections`, `virtual/forward`, and on hardware). Accepted limitation: OSC together with long chains of forwards, scripts and labels can still overflow a stack.
- Mutex order is critical: MIDI OUT, LCD, SD card, and the one of the network task (uIP) only after MIDI OUT. All known deadlocks are fixed (NG-TODO-1, NG-TODO-3, NG-TODO-4, NG-TODO-10, NG-TODO-11); `virtual/locks*` and `virtual/notes` check them, except for OSC, which was tested on an LPC1769 only.
- The virtual tests (Renode, STM32F407 only) cover boot, files and uploads, terminal, button, button matrices, encoder, LEDs, LCD, labels, scripts, forwards, MIDI IN/OUT and the remote control (`ai ...`); analog inputs, CV, motorfaders, keyboards, LED matrices, RGB LEDs, OSC and the other two cores are checked by hand; the device tests check upload, `help`, `sdcard`, the menu of the SCS and the free stacks.
- Scripts are executed differently: the STM32F407 loads them into memory, the smaller cores (and `TokenizedNgr 0`) read them from the SD card while they run; there, only the last section requested by a script is executed (`src/mbng_file_r.c`).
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
- **User access**: MIOS terminal in `terminal.c`, remote control for tests in `terminal_ai.c` (`ai button`, `ai enc`, `ai lcd`, `ai stack`), menu at the J10 buttons in `scs_config.c` (`modules/scs`).
- **MIOS32 modules**: MIDI router and monitor, OSC server and client (`modules/uip_task_standard`), `sequencer` (MIDI clock), `keyboard`, `ainser`, `aout`, `max72xx`, `ws2812`, `fatfs`.

| Task | Priority | Job |
|---|---|---|
| idle task, `APP_Background()` | 0 | menu, LCD, scripts, RGB LEDs, event tick, SD card check and file loading |
| `TASK_Hooks` | +3 | buttons, encoders, analog inputs, CV, keyboards |
| `TASK_MIDI_Hooks` | +3 | MIDI IN, SysEx, terminal, MIDI clock |
| uIP task | +3 | Ethernet, OSC |
