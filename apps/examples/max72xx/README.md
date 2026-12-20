# MAX72xx example

Copyright (C) 2013 Thorsten Klose (tk@midibox.org)\
Licensed for personal non-commercial use only.\
All other rights reserved.

## Required tools

- [MIOS32 C Programming](https://www.ucapps.de/mios32_c.html)

## Required hardware

- MBHP_CORE_STM32 or MBHP_CORE_LPC17
- at least one MAX7219 or MAX7221 connected to J19 of the core module

Demo for the modules/max72xx driver.

A CC event with CC number 16 + n sets the first three digits of MAX72xx
device #n of the first chain to the CC value. The MIOS Terminal shows a
message for each update, and one if no device is mapped to the CC number.
