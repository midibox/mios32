# $Id$
################################################################################
# MIDIO128 V3
#
# First select the core in bash (sets MIOS32_PATH, the core and the LCD), e.g.:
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
#                       cores MBHP_CORE_STM32F4 and MBHP_CORE_LPC17: flash/RAM,
#                       compiler warnings, stack estimate
#   make test-all       the same for all supported cores, incl. MBHP_CORE_STM32
#   make test-virtual   tests with a virtual prototype (Renode): boot, buttons,
#                       scan matrices, MIDI file recorder, OSC and MIDI
#   make test-device    test with a physical device (set MIOS32_TEST_DEVICE):
#                       upload, boot message, terminal
#   make upload         the same, to bring a code change onto the device
#                       The tests build in a temporary folder; project.hex
#                       and project_build/ are not touched. See ci/README.md
#
#   make release VERSION=<version>
#                       run release.sh: builds all cores and creates
#                       release/midio128_v3_<version> with the committed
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
#   perl $MIOS32_PATH/bin/avstack.pl --path <task or function>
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
		  src/midio_sysex.c \
		  src/midio_patch.c \
		  src/midio_din.c \
		  src/midio_dout.c \
		  src/midio_ain.c \
		  src/midio_matrix.c \
		  src/midio_file.c \
		  src/midio_file_p.c \
		  src/mid_file.c \
		  src/seq.c \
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

# AINSER driver
include $(MIOS32_PATH)/modules/ainser/ainser.mk

# FATFS Driver
include $(MIOS32_PATH)/modules/fatfs/fatfs.mk

# FILE Access Layer
include $(MIOS32_PATH)/modules/file/file.mk

# generic sequencer modules
include $(MIOS32_PATH)/modules/sequencer/sequencer.mk

# MIDI file Player
include $(MIOS32_PATH)/modules/midifile/midifile.mk

# USB Mass Storage Device Driver
include $(MIOS32_PATH)/modules/msd/msd.mk

# Sources for Standard Control Surface
include $(MIOS32_PATH)/modules/scs/scs.mk

# common make rules
# Please keep this include statement at the end of this Makefile. Add new modules above.
include $(MIOS32_PATH)/include/makefile/common.mk
