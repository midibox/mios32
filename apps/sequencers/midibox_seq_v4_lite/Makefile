# $Id$

################################################################################
# MIDIbox SEQ V4 Lite (uses most of the code of ../midibox_seq_v4)
#
# First select the core in bash (sets MIOS32_PATH, the core and the LCD), e.g.:
#   source ../../../source_me_MBHP_CORE_STM32F4
# The targets are defined in $(MIOS32_PATH)/include/makefile/common.mk:
#
#   make -j10           build project.hex for the selected core
#                       (objects in project_build/, parallel builds are safe)
#   make clean          remove project_build/ (and midibox_seq_v4/, see the
#                       end of this file)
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
#                       (MBHP_CORE_STM32F4: SRIO, button/LED matrix,
#                       terminal "help", SD card auto-format, steps entered
#                       with GP buttons, PLAY, MIDI clock and notes)
#   make test-device    tests with a physical device via MIOS Studio
#                       (upload, boot message, terminal "help"; set
#                       MIOS32_TEST_DEVICE to a part of the MIDI port name)
#   make upload         the same: a quick way to bring a code change onto
#                       the MIDIbox (builds and uploads project.hex for the
#                       core of the device, also if it runs another
#                       application, e.g. MIDIbox SEQ V4)
#                       The tests build in a temporary folder; project.hex
#                       and project_build/ are not touched. See ci/README.md
#
#   make release VERSION=<version>
#                       run release.sh: builds all cores and creates
#                       release/midibox_seq_v4_lite_<version> with the
#                       committed review (order: skill app-setup,
#                       "Release order")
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

# path to complete MBSEQ V4 application
MIDIBOX_SEQ_V4_PATH = ../midibox_seq_v4
# midibox_seq_v4_lite only contains different files where a selection
# via "#ifdef MBSEQV4L" doesn't make sense

THUMB_SOURCE    = $(MIDIBOX_SEQ_V4_PATH)/core/app.c \
		$(MIDIBOX_SEQ_V4_PATH)/mios32/tasks.c \
		core/seq_hwcfg.c  \
		core/seq_ui.c  \
		core/seq_ui_pages.c \
		core/seq_ui_util.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_led.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_blm8x8.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_tpd.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_cv.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midi_port.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midi_in.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midi_sysex.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midi_router.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midply.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midexp.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_midimp.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_blm.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_cc.c  \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_core.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_scale.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_groove.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_morph.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_humanize.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_robotize.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_lfo.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_chord.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_pattern.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_record.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_live.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_b.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_m.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_s.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_t.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_g.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_c.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_gc.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_bm.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_file_presets.c \
		core/seq_file_hw.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_layer.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_random.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_trg.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_par.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_mixer.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_song.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_terminal.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_terminal_ai.c \
		$(MIDIBOX_SEQ_V4_PATH)/core/seq_statistics.c

# (following source stubs not relevant for Cortex M3 derivatives)
THUMB_AS_SOURCE =
ARM_SOURCE      =
ARM_AS_SOURCE   =

C_INCLUDE = 	-I mios32 \
		-I core \
		-I $(MIDIBOX_SEQ_V4_PATH)/core

A_INCLUDE = 	-I .

LIBS = 		


################################################################################
# Remaining variables
################################################################################

LD_FILE   = 	$(MIOS32_PATH)/etc/ld/$(FAMILY)/$(PROCESSOR).ld
PROJECT   = 	project

DEBUG     =	-g
OPTIMIZE  =	-Os

###
# --> HERE WE SELECT THE MBSEQV4L VARIANT
###
CFLAGS =	$(DEBUG) $(OPTIMIZE) -DMBSEQV4L


################################################################################
# Include source modules via additional makefiles
################################################################################

# sources of programming model
include $(MIOS32_PATH)/programming_models/traditional/programming_model.mk

# application specific LCD driver (selected via makefile variable)
include $(MIOS32_PATH)/modules/app_lcd/$(LCD)/app_lcd.mk

# AOUT Driver
include $(MIOS32_PATH)/modules/aout/aout.mk

# WS2812 RGB LED strip driver
include $(MIOS32_PATH)/modules/ws2812/ws2812.mk

# generic sequencer modules
include $(MIOS32_PATH)/modules/sequencer/sequencer.mk

# Notestack functions
include $(MIOS32_PATH)/modules/notestack/notestack.mk

# BLM_CHEAPO driver
include $(MIOS32_PATH)/modules/blm_cheapo/blm_cheapo.mk

# BLM_SCALAR_MASTER
include $(MIOS32_PATH)/modules/blm_scalar_master/blm_scalar_master.mk

# MIDI file Player
include $(MIOS32_PATH)/modules/midifile/midifile.mk

# FATFS Driver
include $(MIOS32_PATH)/modules/fatfs/fatfs.mk

# FILE Access Layer
include $(MIOS32_PATH)/modules/file/file.mk

# Portable randomize module
include $(MIOS32_PATH)/modules/random/random.mk

# USB Mass Storage Device Driver
include $(MIOS32_PATH)/modules/msd/msd.mk

# For performance measurings
include $(MIOS32_PATH)/modules/freertos_utils/freertos_utils.mk

# UIP driver
include $(MIOS32_PATH)/modules/uip/uip.mk

# UIP Standard Task (with OSC Client/Server)
include $(MIOS32_PATH)/modules/uip_task_standard/uip_task_standard.mk

# common make rules
# Please keep this include statement at the end of this Makefile. Add new modules above.
include $(MIOS32_PATH)/include/makefile/common.mk


# ensure that midibox_seq_v4 directory (contains .o files for build) will be removed as well!
clean:
	rm -rf project_build
	rm -rf midibox_seq_v4
