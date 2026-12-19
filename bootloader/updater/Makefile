# $Id$

################################################################################
# Bootloader updater: checks the MIOS32 bootloader in flash sector 0 at
# its start and programs the bootloader image of this application
# (bsl_image_*.inc) if it differs. Its terminal commands change the bootloader
# settings (fastboot, USB name, device ID, LCD). See README.md
#
# First select the core in bash (sets MIOS32_PATH, the core and the LCD), e.g.:
#   source ../../source_me_MBHP_CORE_STM32F4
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
#                       ci/memusage_baseline.txt; static check: every compiler
#                       warning against ci/static_check_baseline.txt; the
#                       bootloader images are the same as in mios32/
#   make test-all       the same for all supported cores, incl. MBHP_CORE_STM32
#   make test-virtual   tests with the firmware in the Renode emulator
#                       (MBHP_CORE_STM32F4: bootloader check, update of a
#                       damaged bootloader, terminal "help", "store")
#   make test-device    tests with a physical device via MIOS Studio
#                       (upload, bootloader check, terminal "help"; set
#                       MIOS32_TEST_DEVICE to a part of the MIDI port name).
#                       CAUTION: writes the bootloader of the device if it
#                       differs; the device runs the updater afterwards
#   make upload         the same: brings the updater onto the MIDIbox
#                       The tests build in a temporary folder; project.hex
#                       and project_build/ are not touched. See ci/README.md
#
#   make release VERSION=<version>
#                       run release.sh: builds all cores (LPC1768 and
#                       LPC1769 separately) and creates
#                       release/updater_<version> with the committed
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

THUMB_SOURCE    = app.c

# (following source stubs not relevant for Cortex M3 derivatives)
THUMB_AS_SOURCE =
ARM_SOURCE      =
ARM_AS_SOURCE   =

C_INCLUDE = 	-I .
A_INCLUDE = 	-I .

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

# common make rules
include $(MIOS32_PATH)/include/makefile/common.mk
