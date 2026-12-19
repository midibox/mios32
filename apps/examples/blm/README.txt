$Id$

Checks the handling of a button/LED matrix
===============================================================================
Copyright (C) 2008 Thorsten Klose (tk@midibox.org)
Licensed for personal non-commercial use only.
All other rights reserved.
===============================================================================

Required tools:
  -> https://github.com/midibox/mios32/blob/master/doc/MEMO

Currently only STM32 Primer supported!

===============================================================================

Required hardware:
   o MBHP_CORE_STM32 or STM32 Primer
   o at least one MBHP_DIN module
   o at least one MBHP_DOUT module

===============================================================================

This application checks the handling of a Button/LED matrix

See also the original PIC based application:
https://github.com/midibox/mios8/tree/master/apps/examples/button_duoled_matrix

Note, tat the MIOS32 based BLM driver also supports Single, Duo and Triple (RGB) LEDs
(see SR definitions in $MIOS32_PATH/modules/blm/blm.h)

In addition, the two LEDs of STM32 Primer are flashing to send a "sign of life"


The BLM configuration is done in mios32_config.h

===============================================================================
