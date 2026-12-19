# MIDIbox SEQ V4 Lite Hardware Configuration Files

Copy one of these files into the root directory of the SD card.

As long as no SD card is connected, or the file can't be found, the
standard V4L definitions are used, as documented in
[`standard_v4l/MBSEQ_HW.V4L`](standard_v4l/MBSEQ_HW.V4L).

The `MBSEQ_HW.V4L` file can be edited with a common text editor.

> **Note:** the file is loaded **only once**, after startup.
> Unlike other configuration files, it isn't loaded again when the SD card
> is reconnected. This avoids sequencer hiccups during runtime, and covers
> the special case where files should be loaded from an SD card that
> contains a `MBSEQ_HW.V4L` file for different hardware.
