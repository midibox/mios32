# $Id$

################################################################################
# MIDIbox NG
#
# First select the core (sets MIOS32_PATH, the core and the LCD), e.g.:
#   source ../../../source_me_MBHP_CORE_STM32F4
# The targets are defined in $(MIOS32_PATH)/include/makefile/common.mk:
#
#   make -j10           build project.hex for the selected core
#                       (objects in project_build/, parallel builds are safe)
#   make clean          remove project_build/
#   make cleanall       remove project_build/ and project.hex
#                       (needed when switching to another core)
#
#   make test           compile tests and static checks for the priority
#                       cores MBHP_CORE_STM32F4 and MBHP_CORE_LPC17: builds,
#                       flash/RAM and compiler warnings against
#                       ci/memusage_baseline.txt, task stack estimate;
#                       static check: every compiler warning of the make
#                       output against ci/static_check_baseline.txt
#   make test-all       the same for all supported cores, incl. MBHP_CORE_STM32
#   make test-virtual   tests with the firmware in the Renode emulator
#                       (MBHP_CORE_STM32F4: boot, SD card, terminal, buttons,
#                       encoder, LEDs, LCD, MIDI, patch with script)
#   make test-device    upload to a core module, help and sdcard in the terminal
#                       (set MIOS32_TEST_DEVICE, e.g. to "MIOS32")
#   make upload         the same, to bring a code change onto the device
#                       The tests build in a temporary folder; project.hex
#                       and project_build/ are not touched. See ci/README.md
#
#   make release VERSION=<version>
#                       run release.sh: builds all cores and creates
#                       release/midibox_ng_v1_<version> with the committed
#                       review (order: skill app-setup, "Release order")
#   make release RELEASE_DIR=<directory>
#                       the same with any release folder
#
#   make review         show the review in review/ (purpose, memory and
#                       architecture as infographics), no AI needed;
#                       REVIEW_OPEN=0 prints the text only
#   make gen_review     update the measured part of the review (builds all
#                       cores, memory infographic and tables, runs all
#                       tests), no AI, cheap
#   make gen_review_all also let an AI agent rewrite the texts and
#                       infographics in review/ai (costly, on demand;
#                       agent: MIOS32_AI_CMD)
#
# Helpers for the last build (see $(MIOS32_PATH)/bin):
#   perl $MIOS32_PATH/bin/memusage.pl --top 20 project_build/project.elf \
#        project_build/project.bin $MIOS32_PATH/etc/ld/$MIOS32_FAMILY/$MIOS32_PROCESSOR.ld
#                       flash/RAM per region and the largest symbols
#   perl $MIOS32_PATH/bin/avstack.pl --path TASK_Hooks
#                       static stack analysis with the worst-case call path
################################################################################

################################################################################
# following setup taken from environment variables
################################################################################

PROCESSOR =	$(MIOS32_PROCESSOR)
FAMILY    = 	$(MIOS32_FAMILY)
BOARD	  = 	$(MIOS32_BOARD)
LCD       =     $(MIOS32_LCD)


################################################################################
# Source Files, include paths and libraries
################################################################################

THUMB_SOURCE    = src/app.c \
		  src/mbng_sysex.c \
		  src/mbng_patch.c \
		  src/mbng_event.c \
		  src/mbng_din.c \
		  src/mbng_dout.c \
		  src/mbng_dio.c \
		  src/mbng_rgbled.c \
		  src/mbng_enc.c \
		  src/mbng_ain.c \
		  src/mbng_ainser.c \
		  src/mbng_kb.c \
		  src/mbng_matrix.c \
		  src/mbng_cv.c \
		  src/mbng_mf.c \
		  src/mbng_lcd.c \
		  src/mbng_seq.c \
		  src/mbng_file.c \
		  src/mbng_file_c.c \
		  src/mbng_file_l.c \
		  src/mbng_file_s.c \
		  src/mbng_file_r.c \
		  src/mbng_file_k.c \
                  src/terminal.c \
                  src/terminal_ai.c \
		  src/scs_config.c


# (following source stubs not relevant for Cortex M3 derivatives)
THUMB_AS_SOURCE =
ARM_SOURCE      =
ARM_AS_SOURCE   =

C_INCLUDE = 	-I src
A_INCLUDE = 	-I src

LIBS = 		


################################################################################
# Remaining variables
################################################################################

LD_FILE   = 	$(MIOS32_PATH)/etc/ld/$(FAMILY)/$(PROCESSOR).ld
PROJECT   = 	project

DEBUG     =	-g
OPTIMIZE  =	-Os

CFLAGS =	$(DEBUG) $(OPTIMIZE)


################################################################################
# Include source modules via additional makefiles
################################################################################

# sources of programming model
include $(MIOS32_PATH)/programming_models/traditional/programming_model.mk

# application specific LCD driver (selected via makefile variable)
include $(MIOS32_PATH)/modules/app_lcd/$(LCD)/app_lcd.mk

# MIDI Router (and port handling)
include $(MIOS32_PATH)/modules/midi_router/midi_router.mk

# MIDImon
include $(MIOS32_PATH)/modules/midimon/midimon.mk

# UIP driver
include $(MIOS32_PATH)/modules/uip/uip.mk

# UIP Standard Task (with DHCPC + OSC server and client)
include $(MIOS32_PATH)/modules/uip_task_standard/uip_task_standard.mk

# For performance measurings
include $(MIOS32_PATH)/modules/freertos_utils/freertos_utils.mk

# KEYBOARD driver
include $(MIOS32_PATH)/modules/keyboard/keyboard.mk

# AINSER driver
include $(MIOS32_PATH)/modules/ainser/ainser.mk

# AOUT Driver
include $(MIOS32_PATH)/modules/aout/aout.mk

# MAX72xx Driver
include $(MIOS32_PATH)/modules/max72xx/max72xx.mk

# WS2812 RGB LED strip driver
include $(MIOS32_PATH)/modules/ws2812/ws2812.mk

# Notestack functions
include $(MIOS32_PATH)/modules/notestack/notestack.mk

# FATFS Driver
include $(MIOS32_PATH)/modules/fatfs/fatfs.mk

# FILE Access Layer
include $(MIOS32_PATH)/modules/file/file.mk

# MD5 checksum generator
include $(MIOS32_PATH)/modules/md5/md5.mk

# generic sequencer modules
include $(MIOS32_PATH)/modules/sequencer/sequencer.mk

# USB Mass Storage Device Driver
include $(MIOS32_PATH)/modules/msd/msd.mk

# Sources for Standard Control Surface
include $(MIOS32_PATH)/modules/scs/scs.mk

# common make rules
# Please keep this include statement at the end of this Makefile. Add new modules above.
include $(MIOS32_PATH)/include/makefile/common.mk
