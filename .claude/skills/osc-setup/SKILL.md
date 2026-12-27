---
name: osc-setup
description: "Configure and debug OSC and Ethernet of a MIDIbox (any MIOS32 application with OSC support, e.g. MIDIbox SEQ V4, MIDIbox NG, MIDIO128) with the commands of the MIOS terminal: IP address/DHCP, OSC remote address, ports and transfer mode, UDP monitor, test messages. Use it when a MIDIbox gets no IP address, OSC messages don't arrive, or OSC software (TouchOSC, DAW, own scripts) shall be connected. Needs MIOS Studio only, no sources."
argument-hint: "[what to connect, or the problem]"
---

Connect a MIDIbox to OSC software, or find out why it doesn't work. All you
need is the MIDIbox at USB MIDI and MIOS Studio; the MIOS32 repository isn't
required. `scripts/osc_test.py` (Python 3, no packages) in the folder of this
skill sends and receives OSC test messages (Windows: `py` instead of `python3`).

## Rules

- Reading (`help`, `network`) is always fine. Tell the user before you change
  a setting, and note the old value so that it can be restored.
- Ask before you save (`store`, `save`, ...): in many applications this writes
  the whole session or configuration, not only the network settings.
- Test notes make sounds and can change the state of the connected gear: ask
  first, or use the harmless path `/test`.
- Don't change the firewall, router or network settings of the computer
  without asking.
- Never upload a firmware as part of this procedure.
- Not every application and version has all commands: `help` decides.

## 1. Access to the MIOS terminal

The user can type the commands into the MIOS Terminal window of MIOS Studio,
or you run them in batch mode:

| System | MIOS Studio |
|---|---|
| macOS | `/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio` |
| Linux | `MIOS_Studio` (without display: `xvfb-run MIOS_Studio`) |
| Windows | `start /wait MIOS_Studio.exe` |

```
MIOS_Studio --batch --in="<port>" --out="<port>" --query
MIOS_Studio --batch --in="<port>" --out="<port>" --terminal="network" --wait=2
```

- Always pass `--batch`, otherwise the GUI opens and the command doesn't return.
- `<port>` is a part of the MIDI port name. Each call lists the ports; use the
  first port of the MIDIbox. Options can be repeated and run in this order.
- `--query` prints the application, its version and the board. Note them.
- `--terminal="help"`: if `network` and `set osc_remote` are missing, this
  application or build has no OSC support. Stop here and say so.

**Old firmware:** in MIDIbox SEQ V4 (V4.079 up to early builds of V4.099) and
MB909, `network` and the network/OSC `set` commands block buttons and playback
until the next restart; the terminal still works. Warn the user before the
first command, power-cycle the MIDIbox afterwards, and recommend an update.

## 2. Read the current state

`network` prints everything:

| Line | Meaning |
|---|---|
| `Ethernet cable connected: yes` | **only** says that the Ethernet chip was found, not that a cable is plugged in |
| `Ethernet services running: yes` | the MIDIbox has an IP address, OSC is active |
| `DHCP: enabled`, `IP address: not available yet` | still waiting for a DHCP server |
| `OSC1..4 Remote address` / `Remote port` | where the MIDIbox sends to |
| `OSC1..4 Local port` | where the MIDIbox listens |
| `OSC1..4 Transfer Mode` | message format, see section 4 |

There are 4 independent OSC ports. In the application they are MIDI ports
called `OSC1`..`OSC4`: a track, event or router entry must be assigned to one
of them, otherwise nothing is sent.

## 3. IP address

Find out how the MIDIbox is connected:

- **To a router/switch with a router:** `set dhcp on`, wait up to a minute,
  `network`. This is the easiest way.
- **Directly to a computer:** normally there is no DHCP server, so the MIDIbox
  waits forever. Use fixed addresses in the same subnet, e.g. computer
  `192.168.10.1`, MIDIbox `192.168.10.2`, netmask `255.255.255.0`. Choose a
  subnet which the computer doesn't use for another connection (Wi-Fi).
  Or share the internet connection of the computer: then it acts as DHCP server.

```
set dhcp off
set ip 192.168.10.2
set netmask 255.255.255.0
set gateway 192.168.10.1
```

`set ip`, `set netmask` and `set gateway` are refused while DHCP is on. Without
DHCP, use an address outside of the DHCP range of the router.

Check with `ping <address of the MIDIbox>` from the computer. The first ping
may get lost.

### No IP address, or no answer to ping

1. `Ethernet cable connected: no`: the Ethernet chip wasn't found. Check the
   module and its cable to the core. Several cores search for it only at the
   start: power-cycle the MIDIbox.
2. Is the link up? Check the LEDs at the socket and the network port of the
   computer (macOS `ifconfig`, Linux `ip addr`, Windows `ipconfig`). 10 MBit/s
   half duplex is normal for a MIDIbox.
3. A computer address `169.254.x.x` means: there is no DHCP server on this
   cable, not even for the computer.
4. macOS Internet Sharing is on, but there is still no address: look at the
   log of its DHCP server:
   `/usr/bin/log show --last 5m --info --predicate 'process == "bootpd"'`.
   `no ip addresses` together with `net_range overlaps with subnet` means that
   `/etc/bootpd.plist` has an old entry for the same subnet. Show it to the
   user; it has to be removed with admin rights, after a backup.
5. The server assigned an address, but the MIDIbox doesn't show it: power-cycle
   the MIDIbox. Avoid many repetitions of `set dhcp on`: older firmware loses
   one of 10 network connections each time, until OSC fails
   (`FAILED to create connection`).
6. Ping works from one computer only: are both in the same subnet? Guest
   Wi-Fi and "client isolation" of a router block devices from each other.

## 4. OSC settings

`<con>` is 1..4, ports are 1024..65534. The network services must be running.

```
set osc_remote 1 192.168.10.1        # address of the computer/tablet, not of the MIDIbox
set osc_remote_port 1 8001           # the port on which the software listens
set osc_local_port 1 8000            # the port on which the MIDIbox listens
set osc_mode 1 0                     # transfer mode; without mode: prints the list
```

The ports are crossed: the *send* port of the software is the *local* port of
the MIDIbox, the *receive* port of the software is the *remote* port.

Rules for received messages:

- The MIDIbox accepts messages from the **remote address only**. Any sender
  is accepted with `set osc_remote <con> 255.255.255.255`, but then messages are
  also sent to all devices of the network (broadcast): only for tests.
- The first OSC port with matching local port and remote address gets the
  message. If two OSC ports use the same remote address, give them different
  local ports.
- The transfer mode must match the format of the message, only `/midi` is
  accepted in each mode.

| Mode | Name | Note C-3 (60), velocity 100, channel 1 | CC 7 = 64, channel 1 |
|---|---|---|---|
| 0 | MIDI Messages | `/midi1 ,m 00 90 3c 64` | `/midi1 ,m 00 b0 07 40` |
| 1 | Text (Integer) | `/1/note ,ii 60 100` | `/1/cc ,ii 7 64` |
| 2 | Text (Float) | `/1/note ,if 60 0.787` | `/1/cc ,if 7 0.504` |
| 3 | Pianist Pro | `/mcmpp/key/60/1 ,f 0.787` | `/mcmpp/cc/7/1 ,f 0.504` |
| 4 | TouchOSC | `/1/note_60 ,f 0.787` | `/1/cc_7 ,f 0.504` |

- Mode 0: `/midi1`..`/midi4` for OSC1..OSC4, `/midi` = OSC1. The number in the
  path selects the port, independent from the connection. SysEx is sent as blob
  (`,b`).
- Modes 1, 2 and 4: the first number is the MIDI channel 1..16. Note Off is a
  note with value 0. There are also `polypressure`, `programchange`,
  `aftertouch` and `pitchbend` (mode 4: `pitch`).
- Which one? Software that supports the MIDI type of OSC: 0. Own scripts and
  Max/Pd: 1 or 2. TouchOSC: 4, or 0 if its layout sends MIDI messages.

## 5. Test it

First the connection, then the content, one direction after the other.
`<skill>` is the folder of this skill.

**Computer → MIDIbox**

1. `set udpmon 3` (all packets to ports >= 1024)
2. `python3 <skill>/scripts/osc_test.py send <MIDIbox address> <local port> /test`
3. Watch the terminal. In batch mode, use a long `--wait` (e.g.
   `--terminal="set udpmon 3" --wait=10`) and send in the meantime.
4. `set udpmon 0`

| Terminal | Meaning |
|---|---|
| `[UDP:OSC_RECEIVED] from ...` | arrived and assigned to an OSC port: if nothing happens now, check format, transfer mode, MIDI channel and the settings of the application |
| `[UDP:UNMATCHED_PORT] from <address>:... to port <port>` | arrived, but the port isn't a local port, **or** the sender isn't the remote address: compare both with `network` |
| nothing | didn't reach the MIDIbox: address, subnet, firewall, cable |

Then a real message in the format of the transfer mode, e.g. for mode 1 a note
on and off (makes a sound!):

```
python3 <skill>/scripts/osc_test.py send <address> 8000 /1/note i:60 i:100
python3 <skill>/scripts/osc_test.py send <address> 8000 /1/note i:60 i:0
```

**MIDIbox → computer**

1. `python3 <skill>/scripts/osc_test.py listen <remote port> --seconds 20`
2. Let the MIDIbox send: play a track or move a control that is assigned to the
   OSC port.
3. Nothing arrives:
   - Is `OSC1..4 Remote address` the address of **this** computer? It can change
     with DHCP: reserve a fixed address in the router.
   - Does the firewall of the computer block incoming UDP packets?
   - `Address already in use`: another program (also the OSC tool of MIOS
     Studio) uses the port. macOS/Linux: `lsof -nP -iUDP:<port>`, Windows:
     `netstat -ano -p udp`.
   - Is the event really assigned to the OSC port? `set udpmon 2` shows sent
     messages as `[UDP:OSC_SEND]` (don't rely on the address in this line).

No Python? The OSC tool of MIOS Studio (menu Tools) sends and shows messages
as well: remote host = address of the MIDIbox, its write port = local port of
the MIDIbox, its read port = remote port of the MIDIbox.

Switch the UDP monitor off afterwards (`set udpmon 0`), and don't use it while
the MIDIbox plays longer or sends many events: it prints every message, which
costs time and can block the MIDIbox in the worst case (then: power cycle).

## 6. Save

The `set` commands are active immediately, but lost after a power cycle.
`help` shows how the application saves:

| Command in `help` | Examples | What is saved |
|---|---|---|
| `store` (or `save`) without name | MIDIbox SEQ V4 | the session and the global configuration |
| `save <name>` | MIDIbox NG, MIDIO128, LoopA | a configuration file on SD card. This overwrites a hand-edited file of the same name: ask, and make a copy before |
| `store` with `restore` (presets) | MIDIbox KB, LC, MM | the presets in the internal EEPROM |

Ask the user, save, then let the user power-cycle the MIDIbox and check
`network` again: this proves that the settings are saved.

## Report

Tell the user in a few lines: the cause (or what is still open), the final
settings of the MIDIbox, the matching settings for the OSC software (host,
send port, receive port, format), what was tested in which direction, and
whether it's saved.
