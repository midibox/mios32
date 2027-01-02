# MIDIbox SEQ V4 - Review

A 16-track MIDI and CV/gate step sequencer of the MIDIbox platform: V4 on the LPC1769 and STM32F103 core modules, V4+ with more memory on the STM32F407; patterns, songs and the hardware setup are stored on an SD card, and terminal commands (`ai ...`) let scripts and AI assistants compose on it.

Measured 2027-01-02, commit `4693515c` + uncommitted changes (`make gen_review`) · ⚠️ AI part 2027-01-01, commit `d47e15d1`: **6 newer commit(s), may be outdated** (`make gen_review_all`)

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 24s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 18s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | virtual prototype (Renode): boot, boot message, terminal command, a button press, MIDI out | 18s, 10 of 10 checks ok |
| ✅ passed | `device/boot` | physical device (MIOS Studio): upload, boot message, terminal command | 24s, 7 of 7 checks ok |
| ✅ passed | `compile/midi_scheduler` | - | additional test, 1s, 16 of 16 checks ok |
| ✅ passed | `virtual/ai_remote` | - | additional test, 69s, 17 of 17 checks ok |
| ✅ passed | `virtual/clock` | - | additional test, 17s, 4 of 4 checks ok |
| ✅ passed | `virtual/hwcfg` | - | additional test, 43s, 19 of 19 checks ok |
| ✅ passed | `virtual/manual` | - | additional test, 113s, 22 of 22 checks ok |
| ✅ passed | `virtual/network` | - | additional test, 40s, 6 of 6 checks ok |
| ✅ passed | `virtual/osc` | - | additional test, 23s, 6 of 6 checks ok |
| ✅ passed | `virtual/partitions` | - | additional test, 79s, 19 of 19 checks ok |
| ✅ passed | `virtual/sdlocks` | - | additional test, 66s, 11 of 11 checks ok |
| ✅ passed | `virtual/session` | - | additional test, 30s, 15 of 15 checks ok |
| ✅ passed | `virtual/songmode` | - | additional test, 179s, 6 of 6 checks ok |
| ✅ passed | `virtual/songpos` | - | additional test, 16s, 10 of 10 checks ok |
| ✅ passed | `virtual/songswitch` | - | additional test, 47s, 8 of 8 checks ok |
| ✅ passed | `virtual/upload` | - | additional test, 22s, 17 of 17 checks ok |
| ✅ passed | `device/remote` | - | additional test, 16s, 11 of 11 checks ok |

4 expected · 19 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_seq_v4           for MBHP_CORE_STM32F4  ... ok
Building midibox_seq_v4           for MBHP_CORE_LPC17    ... ok
Building midibox_seq_v4           for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_seq_v4           MBHP_CORE_STM32F4   495.5K/1024.0K   528.5K    72.6K/128.0K    55.4K    0.0K/64.0K       0       0     51/51
midibox_seq_v4           MBHP_CORE_LPC17      425.6K/512.0K    86.4K     31.6K/32.0K     0.4K   30.6K/32.0K       0       0       8/8
midibox_seq_v4           MBHP_CORE_STM32      432.4K/512.0K    79.6K     59.3K/64.0K     4.7K             -       0       0       6/6

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_Hooks                 2712   2100  129%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>Button_Handler@seq_ui_disk.o>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_MIDI_Hooks            2860   2100  136%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>SEQ_UI_REMOTE_MIDI_Receive>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  UIP_TASK_Handler           1056   2100   50%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_MIDI                  2380   2100  113%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_Period1mS             2728   2100  129%  SEQ_TASK_Period1mS>SEQ_BLM8X8_ButtonHandler>APP_SEQ_BLM8X8_NotifyToggle>SEQ_UI_Button_Handler>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_Period1mS_LowPrio     2032   1400  145%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_UI_LCD_Handler>LCD_Handler@seq_ui_edit.o>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_LPC17    TASK_Hooks                 2076   1000  207%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>Button_Handler@seq_ui_disk.o>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_MIDI_Hooks            2224   1400  158%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>SEQ_UI_REMOTE_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    UIP_TASK_Handler            956   1000   95%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendDebugStringBody>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_LPC17    TASK_MIDI                  1752   1400  125%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_Period1mS             2092   1400  149%  SEQ_TASK_Period1mS>SEQ_BLM8X8_ButtonHandler>APP_SEQ_BLM8X8_NotifyToggle>SEQ_UI_Button_Handler>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_Period1mS_LowPrio     1976   1400  141%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_UI_LCD_Handler>LCD_Handler@seq_ui_edit.o>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_Hooks                 2132   1000  213%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>Button_Handler@seq_ui_disk.o>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_MIDI_Hooks            2272   1400  162%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>SEQ_UI_REMOTE_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    UIP_TASK_Handler           1056   1000  105%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_MIDI                  1808   1400  129%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_Period1mS             2148   1400  153%  SEQ_TASK_Period1mS>SEQ_BLM8X8_ButtonHandler>APP_SEQ_BLM8X8_NotifyToggle>SEQ_UI_Button_Handler>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_Period1mS_LowPrio     2032   1400  145%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_UI_LCD_Handler>LCD_Handler@seq_ui_edit.o>...  (accepted worst case)

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midibox_seq_v4           for MBHP_CORE_STM32F4  ... ok (28 warnings)
Building midibox_seq_v4           for MBHP_CORE_LPC17    ... ok (5 warnings)
Building midibox_seq_v4           for MBHP_CORE_STM32    ... ok (3 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (28, 0 of them in apps/sequencers/midibox_seq_v4)
  ok      MBHP_CORE_LPC17: no new warnings (5, 1 of them in apps/sequencers/midibox_seq_v4)
  ok      MBHP_CORE_STM32: no new warnings (3, 0 of them in apps/sequencers/midibox_seq_v4)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
LCD after 1.5 s:
  | MIDIbox SEQ V4+.099 (C) 2026 T. Klose                                           
  | Searching for SD Card...                                                        
LCD after 4 s:
  | G1T1   Def. Chn. 1    PA:Note   TA:Gate Step  1   C-3  Vel:100 Len: 75%    NoCat
  | C-3 <---- ---- ---- C-3  ---- ---- ---- C-3  ---- ---- ---- C-3  ---- ---- ---- 
  ok      boot message 'MIDIbox SEQ V4' after 1.5 s
  ok      no SD card error after 4 s
  ok      edit page of G1T1 after 4 s
Terminal output of 'help' and 'network' (76 lines):
  | Welcome to MIDIbox SEQ V4+.099!
  | Following commands are available:
  |   system:         print system info
  |   help:           this page
  ok      terminal: 'help' answers with 'Welcome to MIDIbox SEQ V4'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      terminal: 'network' prints the network info (PLAY must still work after it)
  ok      PLAY: MIDI Start (FA) is the first byte at MIDI OUT1 (got: fa)
  ok      PLAY: 101 MIDI clocks in 1.8 s (140 BPM, expected 100..103)
Note On events (step:note:velocity): step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100 step17:3c:100
  ok      16 steps played (last step: 17)
  ok      4 notes in 16 steps: C-3 (3c), velocity 100 on steps 1, 5, 9, 13 (got: step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100)
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIOS32' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (MIDIbox SEQ V4+.099)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
  ok      query after the upload: the core runs 'MIDIbox SEQ V4+.099'
Terminal output of 'help' (52 lines):
  | Welcome to MIDIbox SEQ V4+.099!
  | Following commands are available:
  |   system:         print system info
  |   memory:         print memory allocation info
  |   sdcard:         print SD Card info
  |   sdcard_format:  formats the SD Card (you will be asked for confirmation)
  |   global:         print global configuration
  |   config:         print local session configuration
  |   tracks:         print overview of all tracks
  |   track <track>:  print info about a specific track
  |   ai [help]:      commands for AI assistants and scripts (machine-readable)
  |   mixer:          print current mixer map
  |   song:           print current song info
  |   grooves:        print groove templates
  |   bookmarks:      print bookmarks
  |   router:         print MIDI router info
  |   tpd <string>:   print a scrolled text on the TPD
  |   lcd <string>:   print a message on LCD
  |   set router <node> <in-port> <off|channel|all> <out-port> <off|channel|all>: change router setting
  |   set mclk_in  <in-port>  <on|off>: change MIDI IN Clock setting
  |   set mclk_out <out-port> <on|off>: change MIDI OUT Clock setting
  |   set din_testmode <on|off>: change DIN (button/encoder) testmode (current: off)
  |   set blm_port <off|in-port>: change BLM input port (same port is used for output)
  |   set rec_quantisation <1..100>: change record quantisation (default: 10%, current: 10%)
  |   set seq_pattern_log_load_time <on|off>: log pattern load time (current: off)
  |   testaoutpin:    type this command to get further informations about this testmode.
  |   caliaout:       type this command to get further informations about this testmode.
  |   testlcdpin:     type this command to get further informations about this testmode.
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
  |   play or start:  emulates the PLAY button
  |   stop:           emulates the STOP button
  |   store or save:  stores session under the current name on SD Card
  |   restore:        restores complete session from SD Card
  |   saveas <name>:  saves the current session under a new name
  |   new <name>:     creates a new session
  |   delete <name>:  deletes a session
  |   backup:         creates a .tar file of the entire SD card
  |   session:        prints the current session name
  |   sessions:       prints all available sessions
  |   dbg_record:     prints active notes which are recorded
  |   screen_saver:   enables the screen saver immediately
  |   reset:          resets the MIDIbox SEQ (!)
  |   help:           this page
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to MIDIbox SEQ V4+.099!'
  ok      help: 50 commands listed, from 'system' to 'help'
```

</details>

<details><summary>Output of <code>compile/midi_scheduler</code>: passed</summary>

```text
  ok      sustained note, port delay -128 ticks
  ok      sustained note, port delay -5 ticks
  ok      sustained note, port delay 0 ticks
  ok      sustained note, port delay 5 ticks
  ok      sustained note, port delay 127 ticks
  ok      sustained note and echo
  ok      sustained note, FX channels with another port delay
  ok      gate length is never 0
  ok      sustained note is played on shadow out
  ok      no hanging note if the queue is full
  ok      track 16 doesn't change notes of the MIDI file player
  ok      Stop turns off notes of the MIDI file player
  ok      no clock lost if sequencer task is blocked for 1 ticks
  ok      no clock lost if sequencer task is blocked for 255 ticks
  ok      no clock lost if sequencer task is blocked for 256 ticks
  ok      no clock lost if sequencer task is blocked for 1000 ticks
```

</details>

<details><summary>Output of <code>virtual/ai_remote</code>: passed</summary>

```text
  ok      each command is answered: 189 of 189 replies
  lcd1=|G1T1   Def. Chn. 1    PA:Note   TA:Gate Step  1   C-3~ Vel:100 Len: 75%    NoCat|
  lcd2=|C-3~<---- ---- ---- C-3~ ---- ---- ---- C-3~ ---- ---- ---- C-3~ ---- ---- ---- |
  lcd1=|G1T2   Def. Chn. 2    PA:Note   TA:Gate Step  1   C-3~ Vel:100 Len: 75%    NoCat|
  lcd2=|----<---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- |
  lcd1=|G1T2   Def. Chn. 2    PA:Note   TA:Gate Step  5   C-3~ Vel:100 Len: 75%    NoCat|
  lcd2=|---- ---- ---- ---->----<---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- |
  lcd1=|G1T2   Def. Chn. 2    PA:Note   TA:Gate Step  9   C-3~ Vel:100 Len: 75%    NoCat|
  lcd2=|---- ---- ---- ---- ---- ---- ---- ---->C-3~<---- ---- ---- ---- ---- ---- ---- |
  lcd1=|Trk. Type Steps/ParL/TrgL Port Chn. Trk.Layer  controls                         |
  lcd2=|G1T2 Note   128   8    8  Def.*  2  Inst  A    Note                PRESETS  INIT|
  ok      executed buttons and encoders are answered with done=1 and the command (done=1 ai button menu press)
  ok      edit: edit page of G1T1
  ok      track2: G1T2
  ok      datawheel 4: step 5
  ok      gp9: step 9
  ok      gp2 while menu is held: another page
  ok      bpm 10: 140 -> 141 BPM (bpm=141.0 preset_bpm=141.0 ramp=0 bpm_mode=auto master=1 preset=14 scale=0 root=keyb name=Major #end ok )
  ok      play: the sequencer runs
  ok      stop: the sequencer is stopped
  task=MIDI_Hooks size=2100 used=1028 free=1072
  task=Hooks size=2100 used=196 free=1904
  task=MIDI size=2100 used=1132 free=968
  task=Period1mS size=2100 used=164 free=1936
  task=Period1mS_LP size=1400 used=1168 free=232
  task=uIP size=2100 used=348 free=1752
  heap size=20480 free=2904 min_free=2904
  #end ok
  ok      stack: 6 tasks with valid values, heap
  ok      buttons are executed in TASK_Hooks, pressed and depressed (Hooks:32 )
  ok      wrong parameters are rejected: 10 of 10
  ok      144 button names of hwcfg/*/MBSEQ_HW.V4 are known
  ok      ai button lists the names
  ok      drum triggers: step 1 off, step 3 on (..*.*...*...*...)
  ok      drum triggers: accent for step 1 and 3 (o.#.*...*...*...)
```

</details>

<details><summary>Output of <code>virtual/clock</code>: passed</summary>

```text
  ok      15 ms clocks: last tick after 14147 us (expected 14062 +-600)
  ok      20 ms clocks: last tick after 18991 us (expected 18750 +-600)
  ok      120 clocks: 1920 ticks, none lost (got <ticks>:<wrong>: 1920:0)
  ok      delay of MIDI OUT1 follows the tempo (got: 9 11 10 8 ticks, expected 9 11 ... 8|9)
```

</details>

<details><summary>Output of <code>virtual/hwcfg</code>: passed</summary>

```text
  ok      EDIT: '^G1T1 .*TA:Gate Step', LEDs EDIT TRACK1 GROUP1
  ok      TRACK3: '^G1T3 ', LEDs EDIT TRACK3 GROUP1
  ok      TRACK1, GROUP2: '^G2T1 ', LEDs EDIT TRACK1 GROUP2
  ok      PAR_LAYER_B: 'PB:Vel.', LED
  ok      ALL: 'RELATIVE VALUES', LEDs EDIT ALL TRACK1 GROUP1
  ok      ALL again: '^G1T1 +OUT1', LEDs EDIT TRACK1 GROUP1
  ok      pattern of the session: step 1, GP1 GP3 GP4 GP11 GP16
  ok      GP3 clears a step: step 3, GP1 GP4 GP11 GP16
  ok      GP16 clears a step: step 16, GP1 GP4 GP11
  ok      GP3 sets it again: step 3, GP1 GP3 GP4 GP11
  ok      datawheel +4: step 7, GP1 GP3 GP4 GP11
  ok      datawheel -2: step 5, GP1 GP3 GP4 GP11
  ok      encoder GP5 +2: A-1 -> B-1
  ok      encoder GP5 -3: B-1 -> G#1
  ok      MUTE: '> 1<   2    3 ', LEDs MUTE TRACK1 GROUP1
  ok      PATTERN: 'G1: .*G2: .*G3: .*>>> ', LEDs PATTERN TRACK1 GROUP1
  ok      SONG: '^Song  Pos  Actn', LEDs SONG
  ok      MENU + GP6: 'Length  Loop ', LEDs TRACK1 GROUP1
  ok      EDIT, nothing has changed: '^G1T1 .*Step  5   G#1 ', LEDs EDIT TRACK1 GROUP1
```

</details>

<details><summary>Output of <code>virtual/manual</code>: passed</summary>

```text
  ok      channel 1: note: CV 1, velocity: CV , gate: 1, velocity > 100: 1, off: 
  ok      channel 2: note: CV 2, velocity: CV , gate: 2, velocity > 100: 2, off: 
  ok      channel 3: note: CV 3, velocity: CV , gate: 3, velocity > 100: 3, off: 
  ok      channel 4: note: CV 4, velocity: CV , gate: 4, velocity > 100: 4, off: 
  ok      channel 5: note: CV 5, velocity: CV , gate: 5, velocity > 100: 5, off: 
  ok      channel 6: note: CV 6, velocity: CV , gate: 6, velocity > 100: 6, off: 
  ok      channel 7: note: CV 7, velocity: CV , gate: 7, velocity > 100: 7, off: 
  ok      channel 8: note: CV 8, velocity: CV , gate: 8, velocity > 100: 8, off: 
  ok      channel 9: note: CV 1, velocity: CV 2, gate: 1, velocity > 100: 1 2, off: 
  ok      channel 10: note: CV 3, velocity: CV 4, gate: 3, velocity > 100: 3 4, off: 
  ok      channel 11: note: CV 5, velocity: CV 6, gate: 5, velocity > 100: 5 6, off: 
  ok      channel 12: note: CV 7, velocity: CV 8, gate: 7, velocity > 100: 7 8, off: 
  ok      channel 13: note: CV 2, velocity: CV 1, gate: 1, velocity > 100: 1 2, off: 
  ok      channel 14: note: CV 4, velocity: CV 3, gate: 3, velocity > 100: 3 4, off: 
  ok      channel 15: note: CV 6, velocity: CV 5, gate: 5, velocity > 100: 5 6, off: 
  ok      channel 9..12 at the same time: gates 1 3 5 7
  ok      groove page, reference step: lcd2=|G1T1   -- off --         0     on   RefS  1    0    0    0  Preset not editable!|
  ok      groove page, track step:     lcd2=|G1T1   -- off --         0     on   Trk.  1    0    0    0  Preset not editable!|
  ok      track step: groove_track=1
  ok      echo page, last delay:       lcd2=|G1T1   on      0       Rnd2        0%         0%       -24       0%         0%  |
  ok      echo page, one step back:    lcd2=|G1T1   on      0       Rnd1        0%         0%       -24       0%         0%  |
  ok      1:A1 and the stored pattern 1:A4 after loading the session: echo_delay=64t echo_delay=rnd2
```

</details>

<details><summary>Output of <code>virtual/network</code>: passed</summary>

```text
Connections, DHCP off: 8000:10.1.2.4 8000:192.168.1.101 8000:192.168.1.101 8000:192.168.1.101
Connections, DHCP on:  68:255.255.255.255 8000:10.1.2.4 8000:192.168.1.101 8000:192.168.1.101 8000:192.168.1.101
  ok      'set dhcp on': 13 commands answered (got: 13)
  ok      no failed OSC connection
  ok      DHCP off: 4 OSC connections, no DHCP connection (port 68)
  ok      'set osc_remote 2': a connection to 10.1.2.4
  ok      'network': services running with the static address 10.1.2.3
  ok      DHCP on: exactly one DHCP connection (port 68)
```

</details>

<details><summary>Output of <code>virtual/osc</code>: passed</summary>

```text
Locks taken while another one was held (<held> <taken>: count):
  MIDIOUT MIDIIN: 57
  MIDIOUT SDCard: 1
  MIDIOUT UIP: 165
  UIP MIDIIN: 56
  ok      OSC messages received: 357, forwarded to OUT1: 357
  ok      OSC packets sent after this: 60
  ok      the test covers MIDIOUT -> UIP and MIDIOUT -> MIDIIN
  ok      UIP is never held when MIDIOUT is taken
  ok      MIDIIN is never held when MIDIOUT, UIP or SDCard is taken
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/partitions</code>: passed</summary>

```text
  ok            18 configurations found in layer_config[]
  ok      Note    64  16    8   layers/steps/instruments: parameters 16 64 1 / 8 64 1 triggers
  ok      Note   128   8    8   layers/steps/instruments: parameters 8 128 1 / 8 128 1 triggers
  ok      Note   256   4    8   layers/steps/instruments: parameters 4 256 1 / 8 256 1 triggers
  ok      Chord   64  16    8   layers/steps/instruments: parameters 16 64 1 / 8 64 1 triggers
  ok      Chord  128   8    8   layers/steps/instruments: parameters 8 128 1 / 8 128 1 triggers
  ok      Chord  256   4    8   layers/steps/instruments: parameters 4 256 1 / 8 256 1 triggers
  ok       CC     64  16    8   layers/steps/instruments: parameters 16 64 1 / 8 64 1 triggers
  ok       CC    128   8    8   layers/steps/instruments: parameters 8 128 1 / 8 128 1 triggers
  ok       CC    256   4    8   layers/steps/instruments: parameters 4 256 1 / 8 256 1 triggers
  ok      Drum  (4*16/2*64) 16  layers/steps/instruments: parameters 4 16 16 / 2 64 16 triggers
  ok      Drum  (64/2*64) 16    layers/steps/instruments: parameters 1 64 16 / 2 64 16 triggers
  ok      Drum  (2*32/128) 16   layers/steps/instruments: parameters 2 32 16 / 1 128 16 triggers
  ok      Drum  (128/2*128) 8   layers/steps/instruments: parameters 1 128 8 / 2 128 8 triggers
  ok      Drum  (2*64/2*128) 8  layers/steps/instruments: parameters 2 64 8 / 2 128 8 triggers
  ok      Drum  (2*64/256) 8    layers/steps/instruments: parameters 2 64 8 / 1 256 8 triggers
  ok      Drum  (64/64) 16      layers/steps/instruments: parameters 1 64 16 / 1 64 16 triggers
  ok      Drum  (128/128) 8     layers/steps/instruments: parameters 1 128 8 / 1 128 8 triggers
  ok      Drum  (256/256) 4     layers/steps/instruments: parameters 1 256 4 / 1 256 4 triggers
```

</details>

<details><summary>Output of <code>virtual/sdlocks</code>: passed</summary>

```text
  ok      play: terminal still alive, 'help' is answered
  ok      stop: terminal still alive, 'help' is answered
  ok      locks: terminal still alive, 'help' is answered
  ok      play: session loaded 6 times (expected 6)
  ok      play: MIDI clock sent 829 times, longest gap 45 ms
  ok      play: MIDI IN and USB handled 103 times in 170 ms while files are copied, longest gap 13 ms
  ok      play: session copied, 100 %
  ok      stop: session copied, 100 %
  ok      stop: patterns 0x06 0x06 0x06 0x06 (expected 0x06 for each group)
  ok      locks: patterns 0x06 0x06 0x06 0x06 (expected 0x06 for each group)
  ok      locks requested in a critical section:
```

</details>

<details><summary>Output of <code>virtual/session</code>: passed</summary>

```text
  ok      start: 1:A2 and 2:A3 of MBSEQ_C.V4 are loaded
  ok      playing: 1:A1 is requested, 1:A2 still played
  ok      1:A1 is selected after the end of the pattern
  ok      OUT1, track 1: 1:A2, from step 17 on 1:A1 (step:channel:note:velocity): 1:1:41:90 3:1:43:90 4:1:44:90 11:1:51:90 16:1:56:90 17:1:25:90 21:1:29:90 25:1:33:90 29:1:37:90
  ok      OUT2, track 2: the same (step:channel:note:velocity): 1:2:41:91 3:2:43:91 4:2:44:91 11:2:51:91 16:2:56:91 17:2:25:91 21:2:29:91 25:2:33:91 29:2:37:91
  ok      OUT1, track 5: 2:A3 all the time (step:channel:note:velocity): 2:5:74:90 7:5:79:90 15:5:87:90 18:5:74:90 23:5:79:90
  ok      edit: port OUT1, channel 1, step 6 is set
  ok      save page: 1:A4 is selected with the encoder
  ok      1:A1 is selected again
  ok      1:A1 isn't changed on the SD card (step:channel:note:velocity): 1:1:25:90 5:1:29:90 9:1:33:90 13:1:37:90
  ok      session loaded again: 1:A2 and 2:A3 of MBSEQ_C.V4
  ok      1:A4 contains the stored pattern
  ok      1:A4 contains the additional step 6 (step:channel:note:velocity): 1:1:25:90 5:1:29:90 6:1:30:90 9:1:33:90 13:1:37:90
  ok      each note of midi_out1 gets its note off (0 hanging)
  ok      each note of midi_out2 gets its note off (0 hanging)
```

</details>

<details><summary>Output of <code>virtual/songmode</code>: passed</summary>

```text
  ok      measures: same state as in playback at 10 song positions (3 song steps)
  ok      ratopc: same state as in playback at 10 song positions (3 song steps)
  ok      guide: same state as in playback at 12 song positions (3 song steps)
  ok      guideswitch: same state as in playback at 9 song positions (4 song steps)
  ok      longmeasure: same state as in playback at 8 song positions (3 song steps)
  ok      songjump: same state as in playback at 10 song positions (3 song steps)
```

</details>

<details><summary>Output of <code>virtual/songpos</code>: passed</summary>

```text
Played ticks (<first tick>:<number>): 0:224 0:105 480:105 1536:137 0:256 0:56
  ok      Master mode: F2 is ignored, no jump (got: 0:224, expected tick 0 and more than 150 ticks)
  ok      F2 + Start: starts at tick 0 (got: 0:105)
  ok      F2 + Continue + clock: starts at tick 480 (got: 480:105)
  ok      F2 + Continue: reference step 5 (got: 0x05 0x00)
  ok      F2 + Continue + 3 clocks: starts at tick 1536 (got: 1536:137)
  ok      F2 + Continue + 3 clocks: no clock is lost (got: 1536:137, expected at least 129 ticks)
  ok      Start, 16 clocks interrupted by 3 x Stop/Continue: 256 ticks from tick 0 (got: 0:256)
  ok      Stop + Start while running: starts at tick 0 (got: 0:56)
  ok      MIDI OUT1: Start/Continue/Stop events (got: fa fc fa fc fb fc fb fc fa fc fb fc fb fc fb fc fa fc, expected: fa fc fa fc fb fc fb fc fa fc fb fc fb fc fb fc fa fc)
  ok      no further jumps (got: none)
```

</details>

<details><summary>Output of <code>virtual/songswitch</code>: passed</summary>

```text
  ok      140 BPM, group 1: 4 measures, first step from the old pattern: 0
  ok      140 BPM, group 2: 4 measures, first step from the old pattern: 0
  ok      200 BPM, group 1: 7 measures, first step from the old pattern: 0
  ok      200 BPM, group 2: 7 measures, first step from the old pattern: 0
  ok      240 BPM, group 1: 8 measures, first step from the old pattern: 0
  ok      240 BPM, group 2: 8 measures, first step from the old pattern: 0
  ok      300 BPM, group 1: 10 measures, first step from the old pattern: 0
  ok      300 BPM, group 2: 10 measures, first step from the old pattern: 0
```

</details>

<details><summary>Output of <code>virtual/upload</code>: passed</summary>

```text
  ok      /PRESETS/TRKLABEL.V4P: SEQ_FILE_PRESETS_Load
  ok      number of labels (presets info 0x0D 0x08 0x10 0x00 -> 0x03 0x08 0x10 0x00)
  ok      MBSEQ_G.V4 of the session: SEQ_FILE_G_Load
  ok      the new groove is active: 0x0B
  ok      MBSEQ_G.V4 of another session: not loaded
  ok      the groove hasn't changed: 0x0B
  ok      MBSEQ_G.V4 in the root directory: not loaded
  ok      the groove hasn't changed: 0x0B
  ok      MBSEQ_C.V4 of the session, lower case: SEQ_FILE_C_Load
  ok      the new tempo is active: preset_bpm=133.0
  ok      the selected patterns haven't changed
  ok      MBSEQ_BM.V4 of the session: SEQ_FILE_BM_Load
  ok      /MBSEQ_BM.V4: SEQ_FILE_BM_Load
  ok      /MBSEQ_GC.V4: SEQ_FILE_GC_Load
  ok      /PRESETS/A: not loaded
  ok      /MBSEQ_HW.V4: SEQ_FILE_HW_Load
task=MIDI_Hooks size=2100 used=1068 free=1032
  ok      help is answered
```

</details>

<details><summary>Output of <code>device/remote</code>: passed</summary>

```text
  ok      the core runs 'MIDIbox SEQ V4+.099'
  ok      each of the 168 commands is answered with ok: 168
  ok      111 buttons and encoders are executed without timeout
  | task=MIDI_Hooks size=2100 used=1020 free=1080
  | task=Hooks size=2100 used=220 free=1880
  | task=MIDI size=2100 used=1132 free=968
  | task=Period1mS size=2100 used=148 free=1952
  | task=Period1mS_LP size=1400 used=1168 free=232
  | task=uIP size=2100 used=380 free=1720
  | heap size=20480 free=2904 min_free=2904
  ok      free stack of each task at least 128 bytes, free heap
  ok      SD card: same files before and after the test (270 entries)
  ok      edit: edit page of track G1T1
  ok      track2: G1T2
  ok      gp2 while menu is held: another page
  ok      play: the sequencer runs
  ok      track1: edit page again, after 50 changes of the track
  ok      stop: the sequencer is stopped
```

</details>

## Findings

- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 99 % (0.4 KB free), RAMAHB 96 % (1.4 KB free); STM32F103: RAM 93 % (4.7 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 5 of 6 tasks (up to 145 %); LPC1769 5 of 6 tasks (up to 208 %); STM32F103 6 of 6 tasks (up to 213 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 51, LPC1769 8, STM32F103 6.

![Memory consumption](memory.svg)

From the code review (AI, commit `d47e15d1`):

- The LPC1769 is the memory limit: any new static buffer on V4 must be paid for elsewhere; the STM32F407 (V4+) has plenty of headroom and its 64 KB CCM RAM is unused.
- The stack estimates exceed the configured sizes partly through paths that can't occur together: on the STM32F407 the possible paths fit (calculated, and the largest ones measured); on the LPC1769 and STM32F103 the estimates are accepted. Don't add large local arrays to functions which are called deep in the sequencer core or while recording (SEQ-TODO-1).
- Mutex order is critical: MIDI OUT, then uIP, then MIDI IN; MIDI OUT before SD card; never take one in a critical section. The freezes found with OSC and with the SD card are fixed (SEQ-TODO-4, SEQ-TODO-5; checked by `virtual/osc` and `virtual/sdlocks`). Disk operations run in the calling task by intention (SEQ-TODO-3).
- Pattern changes in song mode: the ticks of the next step can be generated before the new pattern has been loaded (`SEQ_CORE_AddForwardDelay()` in `core/seq_core.c`, loading in `TASK_Period1mS`); then the first step comes from the old pattern and "Restart all Tracks on Pattern Change" takes effect one step late (seen in Renode, not checked on hardware).
- The virtual tests (Renode, STM32F407 only) cover boot, the front panel of the standard hardware configuration, sessions with patterns and notes at MIDI OUT, MIDI clock slave mode, song mode, network settings, OSC, sessions copied while playing, uploaded configuration files, CV/gate outputs, and the remote control with `ai button/enc/lcd`; the effects chain, most UI pages, front panels with button/LED matrices, a real Ethernet chip and everything specific to the LPC1769 and STM32F103 are checked by hand.
- The `ai` terminal commands (`core/seq_terminal_ai.c`) are an interface for scripts and the skill `seq-compose`: an incompatible change needs a new `AI_PROTOCOL_VERSION` and an update of the skill and `doc/AI_COMPOSE.md`. MIDIbox SEQ V4 Lite shares most of `core/`: test it as well, and add new source files to its `Makefile`, too.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and tasks**: `core/app.c` connects the MIOS32 hooks to the `SEQ_*` modules; `mios32/tasks.c` creates the tasks and 5 mutexes.
- **Sequencer engine**: `core/seq_core.c` (ticks, steps, effects chain), data model in `seq_layer.c`, `seq_par.c`, `seq_trg.c`, `seq_cc.c`; songs and patterns in `seq_song.c`, `seq_pattern.c`.
- **Effects**: `seq_robotize.c`, `seq_humanize.c`, `seq_lfo.c`, `seq_groove.c`, `seq_scale.c`; echo and limit in `seq_core.c`.
- **MIDI and CV**: `seq_midi_in.c`, `seq_midi_router.c`, `seq_record.c`, `seq_live.c`, `seq_cv.c`; MIDI OUT queue and BPM in `modules/sequencer`.
- **User interface**: 53 files `core/seq_ui*.c`, 58 pages; buttons and LEDs mapped at runtime from `MBSEQ_HW.V4` (`hwcfg/`).
- **Storage**: `core/seq_file*.c` (sessions, banks, songs, mixer, grooves, config), `seq_midimp.c`, `seq_midexp.c`.
- **Remote control**: terminal in `seq_terminal.c`, its `ai ...` commands for scripts, tests and AI assistants in `seq_terminal_ai.c` (`doc/AI_COMPOSE.md`), `seq_blm.c`, remote UI in `seq_ui.c`, OSC in `modules/uip_task_standard`.
- **Emulation**: `macos/` (maintained), `ipad/` and `gnustep/` run the same core.

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT, CV |
| `TASK_Period1mS` | +2 | pattern switch, fast LEDs, BLM scan |
| `TASK_Period1mS_LowPrio` | +2 | LCD/LED redraw, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoders; MIDI IN and SysEx |
