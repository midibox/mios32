# MIOS32 Terminal

Copyright (C) 2009 Thorsten Klose (tk@midibox.org)
Licensed for personal non-commercial use only.
All other rights reserved.

The command line version of the MIOS Terminal of MIOS Studio: it prints the
messages a core sends with `MIOS32_MIDI_SendDebug*`, and sends commands to the
callback that the application installed with
`MIOS32_MIDI_DebugCommandCallback_Init()`.

Besides the interactive terminal it has a server mode: the server keeps the
MIDI ports open, and `--send` clients pass commands through it with low
latency. This is how scripts and AI assistants talk to a core.

## Building

MacOS and Linux, with PortMidi:

| System | PortMidi |
|---|---|
| MacOS | `brew install portmidi` |
| Debian/Ubuntu | `sudo apt install libportmidi-dev` |

```
make          # builds ./mios32_terminal
make test     # checks the options that need no core
```

Windows: `make.bat` and `makefile.win` (Visual C++, PortMidi from
`$MIOS32_PATH/drivers/gnustep/portmidi`); only the interactive terminal, no
`--server` and `--send`. Not tested with the current version.

## Interactive terminal

```
./mios32_terminal --list                       # the MIDI ports
./mios32_terminal --in <port> --out <port>     # without: asks for the ports
```

A port is given as number or name (exact, or a part of it that matches only
one port, case ignored), e.g. `--in "MIDIbox SEQ V4+ Port 1"`. The port
numbers can change when devices are connected, the names don't.
Each typed line is sent to the core; end with Ctrl-D.

With `--device_id <id>` the SysEx device ID of the core is selected (default 0).

## Server and clients

```
./mios32_terminal --server --in <port> --out <port> &
./mios32_terminal --send "help"
./mios32_terminal --send "track 1" "mixer"     # several commands
./mios32_terminal --send < commands.txt        # one per line, # = comment
```

The server prints everything the core sends (with time stamp) and each command
of a client (`> command`), so it can be watched in a terminal window or
redirected into a log file. It listens on the Unix socket
`/tmp/mios32_terminal-<uid>.sock`, which only the own user can open (other path:
`--socket <path>` or `$MIOS32_TERMINAL_SOCKET`). Only one server can run per
socket; it ends with Ctrl-C or `kill`.

`--send` sends the commands one after another and prints the lines the core
replies. It waits until the reply is complete before the next command is sent,
so the input buffer of the core can't overflow. When is a reply complete?

- Default: when the core sent nothing for `--idle` ms (default 300), or sent
  nothing at all within `--timeout` ms (default 2000).
- `--end`: when the core sent a line starting with `#end`: `#end ok`, or
  `#end error <reason>`. Commands of an application that print this line are
  answered without waiting for the idle time. With `#end error` the remaining
  commands aren't sent.

| Exit code of `--send` | Meaning |
|---|---|
| 0 | ok |
| 1 | the core reported an error (`#end error`), or the command was too long |
| 2 | timeout: no reply (with `--end`: no `#end` line) within `--timeout` ms |
| 3 | no server running, or the connection was lost |

Note: a core keeps only a limited command line (e.g. 100 characters in
MIDIbox SEQ V4); longer commands are cut there.

MacOS: CoreMIDI shares the ports, so MIOS Studio can stay connected to the
same core while the server runs.
