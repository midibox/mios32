# Tests of MIDIO128 V3

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
```

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt` | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning (file, `-W` option and message) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline |
| virtual | `tests/virtual/osc.sh` | Four runs in Renode (MBHP_CORE_STM32F4) with patched network driver functions. 1: OSC messages are forwarded to MIDI OUT1 and MIDI IN2 to OSC at the same time. 2: the order in which the tasks take the locks SDCARD, MIDIOUT, UIP, MIDIIN, also with the sequencer, the recorder, the terminal command `sdcard` and the UDP monitor. 3: four SysEx strings in a single OSC packet are all answered, also after a long answer and with UDP monitor (stack of the uIP task). 4: the Ethernet chip is never accessed during a command of the SD card (both are connected to J16) | a message is lost, the terminal doesn't answer (freeze), a lock is taken in the wrong order, or both chips at J16 are accessed at the same time |
| virtual | `tests/virtual/matrix.sh` | Two 8x8 scan matrices: keys of matrix 2 are held or played while matrix 1 is played and debounced; the MIDI events at OUT1 | an event is lost, doubled or later than 20 ms, or a contact is handled as normal button |

There is no test with a physical device yet.

Update the baselines only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update apps/controllers/midio128_v3` and
`bin/ci_static_check.sh --all-cores --update apps/controllers/midio128_v3`.
