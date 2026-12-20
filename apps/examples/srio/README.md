# Demo application for MIOS32_SRIO driver

Copyright (C) 2008 Thorsten Klose (tk@midibox.org)\
Licensed for personal non-commercial use only.\
All other rights reserved.

## Required tools

- <https://github.com/midibox/mios32/blob/master/doc/MEMO>

## Required hardware

- MBHP_CORE_STM32 or STM32 Primer
- at least one MBHP_DIN module
- at least one MBHP_DOUT module

This application demonstrates the MIOS32_SRIO driver

- DIN pins will be forwarded to DOUT pins
- DIN pins send a MIDI message (Note Events)
- DOUT pins controllable via Note Events
- Encoders at SR 13/14 will send CC events

Pin connections:

- RCLK (A4)      -\> RC pin of MBHP_DIN/DOUT modules
- SPI1_SCLK (A5) -\> SC pin of MBHP_DIN/DOUT modules
- SPI1_MISO (A6) -\> SI pin of MBHP_DIN module
- SPI1_MOSI (A7) -\> SO Pin of MBHP_DOUT module
