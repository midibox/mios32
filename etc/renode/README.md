# Virtual prototype (Renode)

The `virtual` test level (`make test-virtual`) runs the original firmware,
`project.elf` built for MBHP_CORE_STM32F4, in the
[Renode](https://renode.io) emulator. The tests feed buttons and MIDI IN, and
check the LCD, the LEDs, MIDI OUT and RAM, without hardware.

```
source source_me_MBHP_CORE_STM32F4      # bash, from the repository root
cd apps/sequencers/midibox_seq_v4
make test-virtual
```

Renode is installed on the first run by `bin/renode_get.sh`: a pinned
version into `~/.cache/mios32` (macOS on Apple silicon, Linux x86_64 and
arm64; Windows not yet). No other installation is needed. GitHub CI runs the
same tests.

## What is emulated

`MBHP_CORE_STM32F4.repl` (SRIO chain: `MBHP_CORE_STM32F4_srio.repl`) is the platform: Renode's STM32F4DISCOVERY model
(the MBHP_CORE_STM32F4 is based on this board) plus

| Part | Model | Note |
|---|---|---|
| CCM RAM 64 KB | memory | missing in Renode's STM32F4 model |
| Clocks | timers 168/84 MHz, SysTick 168 MHz | Renode's defaults (10/72 MHz) made the delays and the FreeRTOS tick much too slow |
| SPI DMA | SPI1, SPI3 receive DMA | as used by `mios32_spi.c` |
| MIDI IN1/OUT1 (UART0) | `usart2` | Renode's UART |
| MIDI OUT2..4 (UART1..3) | `usart3`, `usart6`, `uart5` | `usart6` (OUT3) added, it's missing in Renode's model |
| SD card at J16 | `MIOS32_SDCard.cs` | Renode's SD card in SPI mode, with the read timing of real cards; chip select RC1 (PB2) via `SPIMultiplexer` |
| ENC28J60 at J16:RC2 | none | the firmware finds no Ethernet chip |
| SRIO chain at J8/J9 | `MIOS32_SRIO.cs` | DIN (buttons) and DOUT (LEDs), 32 shift registers, latched by RC (PB12); optionally up to 16 8x8 button matrices (row select at a DOUT SR, columns at a DIN SR, e.g. MIDIbox SEQ V4 Lite). A scan takes the time of the real SPI transfer (0.78 ms for 32 SRs): the model delays the DMA interrupt |
| USB | none | USB MIDI ports don't work; use MIDI IN1/OUT1 |
| LCD | none | read the application's LCD buffer in RAM instead |

The firmware boots like on the hardware: the bootloader, which every
MIOS32 build links into flash sector 0 of `project.elf`, starts from the reset
vector and starts the application. Its "fastboot" option is enabled in the
bootloader info block (like `set fastboot 1` of the bootloader updater), so it
doesn't wait for an upload request; `RENODE_FASTBOOT=0` disables it.

The SD card gets the image `RENODE_SDCARD`, or by default a new, empty
FAT16 image made by `bin/mkfatimg.py`. Renode works on a copy, the image
isn't changed.

Limitation of the UART model: a byte which is received while the firmware
sends at the same UART can get lost (seen on 2027-01-02 with a MIDI router which
echoed the terminal commands; probably the 16-bit write to the data register is
done as read and write, and the read takes the received byte). Real hardware has
separate registers. In a test use different ports, or wait until the
output has been sent.

## Writing a test

A test is `<app>/ci/tests/virtual/<name>.sh` (see
`.claude/skills/app-tests/SKILL.md`). It uses
`bin/renode_lib.sh`:

```bash
source "$MIOS32_PATH/bin/renode_lib.sh"
elf=$(renode_build MBHP_CORE_STM32F4) || exit 1
cat > "$TEST_OUT/commands.txt" <<CMDS
emulation RunFor "00:00:02"
echo "LED"
sysbus ReadDoubleWord 0x40020C14
CMDS
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1
led=$(renode_value "$TEST_OUT/renode.log" LED)
```

The commands are Renode monitor commands; `bin/renode_lib.sh` lists the
useful ones (run time, MIDI IN/OUT, buttons, LEDs, memory).
`renode_trace <elf> <function> <file>` records each call of a firmware
function with the emulated time and its first four arguments, e.g.
`SEQ_MIDI_OUT_Send` for all notes of MIDIbox SEQ V4, also those for USB. Examples:
`apps/tutorials/001_forwarding_midi/ci/tests/virtual/boot.sh`,
`apps/sequencers/midibox_seq_v4/ci/tests/virtual/boot.sh`,
`apps/sequencers/midibox_seq_v4_lite/ci/tests/virtual/boot.sh` (button
matrix: `sysbus.spi2.srio Matrix`, `MatrixPress`, `MatrixRelease`, see
`MIOS32_SRIO.cs`) and `bootloader/updater/ci/tests/virtual/boot.sh` (flash:
`sysbus WriteByte`/`ReadBytes` on sector 0; erase and program work with
Renode's STM32F4 flash controller).
`renode_terminal_cmd <command>` sends a MIOS terminal command like MIOS Studio
(debug SysEx `F0 00 00 7E 32 00 0D 00 <text> F7` at MIDI IN1, one byte per
ms), `renode_terminal_out <midi_out1.bin>` prints the answer, one line per
debug SysEx message (`F0 00 00 7E 32 <id> 0D 40 <text> F7`) without
control characters. Example: `help` in the SEQ V4 and V4 Lite tests. The
answer comes at the port of the command; `DEBUG_MSG()` of other tasks still
goes to the default debug port (USB, not emulated).
`renode_upload <file> <path>` writes a file to the SD card like the Filebrowser of MIOS
Studio. Example: `apps/sequencers/midibox_seq_v4/ci/tests/virtual/upload.sh`.

Notes:

- Use emulated time (`emulation RunFor`), never wall-clock waits: then a
  run gives the same result on every machine.
- Startup takes about 2.5 s of emulated time, even with fastboot: the
  application's USB and LCD initialisation wait for devices that aren't
  there (MIDIbox SEQ V4: about 1 s). The emulator needs about 2-3 s of
  host time per emulated second.
- The emulated CPU executes 20 MIPS (`RENODE_MIPS`): the timing seen by the
  firmware (timers, SysTick) is right, but code needs more emulated time
  than on the chip. Don't test CPU load or exact execution times here.
- Renode's DMA increments the memory address even if the firmware disables
  the memory increment: the dummy bytes of an SPI transfer without a send
  buffer aren't 0xff. The SD card model ignores them, the SRIO chain doesn't care.
- An application can be busy for some seconds after the boot, e.g. MIDIbox
  SEQ V4 Lite formats an empty SD card automatically (session DEF_V4L, in
  Renode from 6.4 s to 9.4 s): its UI doesn't react meanwhile. Press the
  buttons after such phases (`renode_trace` of a function at their end shows
  the time), not during them.
- MBHP_CORE_LPC17 and MBHP_CORE_STM32 have no Renode platform yet.
- Applications without an own LCD buffer (e.g. MIDIbox NG): `renode_lcd_trace`
  records the calls of `MIOS32_LCD_*`, `renode_lcd_text` prints the display
  content at a given time.
- Files on the SD card: `bin/mkfatimg.py <image> 64 <file> ...` and
  `RENODE_SDCARD`, see `apps/controllers/midibox_ng_v1/ci/tests/virtual/patch.sh`.
- A byte received at a MIDI IN can get lost while the firmware sends at the OUT of the
  same UART: Renode executes the 16 bit write to the data register as read and write, and
  the read removes the received byte. This doesn't happen on the chip. It mostly hits the
  `F7` of a terminal command, since the answer is sent before it arrives; then the next
  command is ignored. If a test sends several commands, send `0xf7` before each of them
  (see `cmd` in `apps/sequencers/midibox_seq_v4/ci/tests/virtual/osc.sh`).
- Pull-ups aren't emulated: open inputs read 0. `renode_j10_open` sets the
  J10 inputs to 1 (menu buttons of `modules/scs`).
- A timer that runs with a high frequency all the time makes the emulation
  slow, e.g. TIM4 of `modules/ws2812` (800 kHz): stop it in the test, if it
  isn't needed (`sysbus WriteDoubleWord 0x40000800 0`).
