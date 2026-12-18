# MIDIbox SEQ V4 Hardware Configuration Files

Copy one of these files into the root directory of the SD card. It
configures the hardware, e.g.:

- assign LED/button/encoder functions
- enable the button/LED matrix
- etc.

As long as no SD card is connected, or the file can't be found, the
standard V4 definitions are used, as documented in
[`standard_v4/MBSEQ_HW.V4`](standard_v4/MBSEQ_HW.V4).

The `MBSEQ_HW.V4` file can be edited with a common text editor.

> **Note:** the file is loaded **only once**, after startup.
> Unlike other configuration files, it isn't loaded again when the SD card
> is reconnected. This avoids sequencer hiccups during runtime, and covers
> the special case where files should be loaded from an SD card that
> contains a `MBSEQ_HW.V4` file for different hardware.
