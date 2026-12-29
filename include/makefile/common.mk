# $Id$
#
# following variables should be set before including this file:
#   - PROCESSOR e.g.: STM32F103RE
#   - FAMILY    e.g.: STM32F10x
#   - BOARD     e.g.: MBHP_CORE_STM32
#   - LCD       e.g.: clcd
#   - LD_FILE   e.g.: $(MIOS32_PATH)/etc/ld/$(FAMILY)/$(PROCESSOR).ld
#   - PROJECT   e.g.: project   # (.lst, .hex, .map, etc... will be added automatically)
#   - THUMB_SOURCE e.g.: main.c (.c only)
#   - THUMB_CPP_SOURCE e.g.: main.cp (.cpp only)
#   - THUMB_AS_SOURCE e.g.: assembly.s (.s only)
#   - ARM_SOURCE e.g.: my_startup.c (.c only)
#   - ARM_CPP_SOURCE e.g.: my_startup.cpp (.cpp only)
#   - ARM_AS_SOURCE e.g.: assembly.s (.s only)
#   - C_INCLUDE     e.g.: -I./ui  # (more include pathes will be added by .mk files)
#   - A_INCLUDE     same for assembly code
#   - DIST      e.g.: ./
#
# Modules can be added by including .mk files from $MIOS32_PATH/modules/*/*.mk
#

# if MIOS32_SHELL environment variable hasn't been set by the user, set it here
# Ubuntu users should set it to /bin/bash from external (-> "export MIOS32_SHELL /bin/bash")
MIOS32_SHELL ?= sh
export MIOS32_SHELL

# select GCC tools
# can be optionally overruled via environment variable
# e.g. for Cortex M3 support provided by CodeSourcery, use MIOS32_GCC_PREFIX=arm-none-eabi
# The usage of arm-elf isn't recommented due to compatibility issues!!!
MIOS32_GCC_PREFIX ?= arm-none-eabi

CC      = $(MIOS32_GCC_PREFIX)-gcc
CPP     = $(MIOS32_GCC_PREFIX)-g++
OBJCOPY = $(MIOS32_GCC_PREFIX)-objcopy
OBJDUMP = $(MIOS32_GCC_PREFIX)-objdump
NM      = $(MIOS32_GCC_PREFIX)-nm
SIZE    = $(MIOS32_GCC_PREFIX)-size

# where should the output files be located
PROJECT_OUT ?= $(PROJECT)_build

# default linker flags
LDFLAGS += -T $(LD_FILE) -mthumb -u _start -Wl,--gc-section  -Xlinker -M -Xlinker -Map=$(PROJECT_OUT)/$(PROJECT).map  -nostartfiles -lstdc++

# for https://launchpad.net/gcc-arm-embedded: enable newlib-nano for better performance
# not compatible with other toolchains (users have to switch to new version, or disable the line below)
LDFLAGS += --specs=nano.specs

# default assembler flags
AFLAGS += $(A_DEFINES) $(A_INCLUDE) -Wa,-adhlns=$(<:.s=.lst)

# define C flags
CFLAGS += $(C_DEFINES) $(C_INCLUDE) -Wall -Wno-format -Wno-switch -Wno-strict-aliasing

# add family specific arguments
ifeq ($(FAMILY),STM32F10x)
CFLAGS += -mcpu=cortex-m3 -mlittle-endian -ffunction-sections -fdata-sections -fomit-frame-pointer
endif

ifeq ($(FAMILY),STM32F4xx)
# leads to a crash - reason not analysed yet
#CFLAGS += -mcpu=cortex-m4 -mfpu=fpv4-sp-d16 -mthumb -mfloat-abi=hard -mlittle-endian -ffunction-sections -fdata-sections -fomit-frame-pointer

# works (but FPU not enabled)
CFLAGS += -mcpu=cortex-m4 -mlittle-endian -ffunction-sections -fdata-sections -fomit-frame-pointer
endif

ifeq ($(FAMILY),LPC17xx)
CFLAGS += -mcpu=cortex-m3 -mlittle-endian -ffunction-sections -fdata-sections -fomit-frame-pointer
endif

ifeq ($(FAMILY),STR9x)
CFLAGS += -mcpu=arm7tdmi -D PACK_STRUCT_END=__attribute\(\(packed\)\) -D ALIGN_STRUCT_END=__attribute\(\(aligned\(4\)\)\) -fomit-frame-pointer -ffunction-sections -mthumb-interwork
endif

# define CPP flags
CPPFLAGS += $(CFLAGS) -fno-rtti -fno-exceptions -Wno-write-strings

# to monitor stack usage via $MIOS32_BIN_PATH/avstack.pl
# see also
# - http://dlbeer.co.nz/oss/avstack.html and 
# - https://mcuoneclipse.com/2015/08/21/gnu-static-stack-usage-analysis/
CFLAGS += -fstack-usage

# convert .c/.s -> .o
THUMB_OBJS = $(THUMB_SOURCE:.c=.o)
THUMB_CPP_OBJS = $(THUMB_CPP_SOURCE:.cpp=.o)
THUMB_AS_OBJS = $(THUMB_AS_SOURCE:.s=.o)
ARM_OBJS = $(ARM_SOURCE:.c=.o)
ARM_CPP_OBJS = $(ARM_CPP_SOURCE:.cpp=.o)
ARM_AS_OBJS = $(ARM_AS_SOURCE:.s=.o)

# convert .s -> .lst
THUMB_AS_LST = $(THUMB_AS_SOURCE:.s=.lst)
ARM_AS_LST = $(ARM_AS_SOURCE:.s=.lst)

# list of all objects
ALL_OBJS = $(addprefix $(PROJECT_OUT)/, $(THUMB_OBJS) $(THUMB_CPP_OBJS) $(THUMB_AS_OBJS) $(ARM_OBJS) $(ARM_CPP_OBJS) $(ARM_AS_OBJS))

# list of all dependency files
ALL_DFILES = $(ALL_OBJS:.o=.d)

# which directories contain source files?
DIRS = $(dir $(THUMB_OBJS) $(THUMB_CPP_OBJS) $(THUMB_AS_OBJS) $(ARM_OBJS) $(ARM_CPP_OBJS) $(ARM_AS_OBJS))

# add files for distribution
DIST += $(MIOS32_PATH)/include/makefile/common.mk $(MIOS32_PATH)/include/c
DIST += $(LD_FILE)

# default rule
all: dirs cleanhex $(PROJECT).hex $(PROJECT_OUT)/$(PROJECT).bin $(PROJECT_OUT)/$(PROJECT).lss $(PROJECT_OUT)/$(PROJECT).sym projectinfo

# define debug/release target for easier use in codeblocks
debug: all
Debug: all
Release: all

# create a release with the release.sh script of the application:
#   make release VERSION=<version>        creates release/<application>_<version>
#   make release RELEASE_DIR=<directory>  creates any other directory
# without release.sh the application is not prepared for automated releases
RELEASE_APP = $(notdir $(CURDIR))
.PHONY: release
release:
	@if [ ! -f release.sh ]; then \
	  echo "$(RELEASE_APP) is not prepared for automated releases (no release.sh in $(CURDIR))"; \
	  exit 1; \
	fi; \
	dir="$(RELEASE_DIR)"; \
	if [ -z "$$dir" ] && [ -n "$(VERSION)" ]; then dir="release/$(RELEASE_APP)_$(VERSION)"; fi; \
	if [ -z "$$dir" ]; then \
	  echo "SYNTAX: make release VERSION=<version>        creates release/$(RELEASE_APP)_<version>"; \
	  echo "        make release RELEASE_DIR=<directory>  creates <directory>"; \
	  exit 1; \
	fi; \
	mkdir -p "$$(dirname "$$dir")" && bash ./release.sh "$$dir"

# create the output directories
dirs:
	@-if [ ! -e $(PROJECT_OUT) ]; then mkdir $(PROJECT_OUT); fi;
	@-$(foreach DIR,$(DIRS), if [ ! -e $(PROJECT_OUT)/$(DIR) ]; \
	 then mkdir -p $(PROJECT_OUT)/$(DIR); fi; )


# rule to create a .hex and .bin file
%.bin : $(PROJECT_OUT)/$(PROJECT).elf
	@$(OBJCOPY) $< -O binary $@
%.hex : $(PROJECT_OUT)/$(PROJECT).elf
	@$(OBJCOPY) $< -O ihex $@
# always create the .hex file again, after cleanhex: otherwise "make -j" without changes can check
# the file before cleanhex removes it, and doesn't create it anymore
$(PROJECT).hex: cleanhex

# rule to create a listing file from .elf
%.lss: $(PROJECT_OUT)/$(PROJECT).elf
	@$(OBJDUMP) -w -h -S -C $< > $@

# rule to create a symbol table from .elf
%.sym: $(PROJECT_OUT)/$(PROJECT).elf
	@$(NM) -n $< > $@

# rule to create .elf file
# (cleanhex is order-only: the old .hex is removed before linking, also with make -j)
$(PROJECT_OUT)/$(PROJECT).elf: $(ALL_OBJS) | cleanhex
	@$(CC) $(CFLAGS) $(ALL_OBJS) $(LIBS) $(LDFLAGS) -o$@


# rule to output project informations
# (depends on the output files, so that it runs after them with make -j)
projectinfo: $(PROJECT).hex $(PROJECT_OUT)/$(PROJECT).bin $(PROJECT_OUT)/$(PROJECT).lss $(PROJECT_OUT)/$(PROJECT).sym
	@echo "-------------------------------------------------------------------------------"
	@echo "Application successfully built for:"
	@echo "Processor: $(PROCESSOR)"
	@echo "Family:    $(FAMILY)"
	@echo "Board:     $(BOARD)"
	@echo "LCD:       $(LCD)"
	@echo "-------------------------------------------------------------------------------"
	$(SIZE) $(PROJECT_OUT)/$(PROJECT).elf
	@grep -E '__ram_start|__ram_end' $(PROJECT_OUT)/$(PROJECT).sym

# default rule for compiling .c programs
# inspired from the "super makefile" published at http://gpwiki.org/index.php/Make
# Rule for creating object file and .d file, the sed magic is to add
# the object path at the start of the file because the files gcc
# outputs assume it will be in the same dir as the source file.
$(PROJECT_OUT)/%.o: %.c
	@echo Creating object file for $(notdir $<)
	@mkdir -p $(dir $@)
	@$(CC) -Wp,-MMD,$(PROJECT_OUT)/$*.dd $(CFLAGS) -mthumb -c $< -o $@
	@sed -e '1s/^\(.*\)$$/$(subst /,\/,$(dir $@))\1/' $(PROJECT_OUT)/$*.dd > $(PROJECT_OUT)/$*.d
	@rm -f $(PROJECT_OUT)/$*.dd

$(PROJECT_OUT)/%.o: %.cpp
	@echo Creating object file for $(notdir $<)
	@mkdir -p $(dir $@)
	@$(CC) -Wp,-MMD,$(PROJECT_OUT)/$*.dd $(CPPFLAGS) -mthumb -c $< -o $@
	@sed -e '1s/^\(.*\)$$/$(subst /,\/,$(dir $@))\1/' $(PROJECT_OUT)/$*.dd > $(PROJECT_OUT)/$*.d
	@rm -f $(PROJECT_OUT)/$*.dd

$(PROJECT_OUT)/%.o: %.s
	@echo Creating object file for $(notdir $<)
	@mkdir -p $(dir $@)
	@$(CC) -Wp,-MMD,$(PROJECT_OUT)/$*.dd $(ASFLAGS) -mthumb -c $< -o $@
	@sed -e '1s/^\(.*\)$$/$(subst /,\/,$(dir $@))\1/' $(PROJECT_OUT)/$*.dd > $(PROJECT_OUT)/$*.d
	@rm -f $(PROJECT_OUT)/$*.dd

# Includes the .d files so it knows the exact dependencies for every
# source.
-include $(ALL_DFILES)

# TODO: solution to differ between THUMB and ARM objects!
# we could search in the ARM*OBJS list and prevent the usage of -mthumb in this case
#$(ARM_OBJS) : %.o : %.c
#	$(CC) -c $(CFLAGS) $< -o $@

#$(ARM_CPP_OBJS) : %.o : %.cpp
#	$(CPP) -c $(CPPFLAGS) $< -o $@

#$(ARM_AS_OBJS) : %.o : %.s
#	$(CC) -c $(AFLAGS) $< -o $@


# clean temporary files
clean:
	rm -rf $(PROJECT_OUT)

# clean project image
# KEEP_HEX=1: the .hex file isn't removed; set by the test scripts (bin/ci_*.sh, bin/renode_lib.sh,
# bin/device_lib.sh), which link in a temporary folder with PROJECT_OUT=<folder>
cleanhex:
ifneq ($(KEEP_HEX),1)
	rm -f $(PROJECT).hex
endif

# clean temporary files + project image
cleanall: clean cleanhex

# run the tests of the application in ci/tests/<level> (see $(MIOS32_PATH)/bin/ci_run_tests.sh)
# builds are done in a temporary folder, project.hex and $(PROJECT_OUT) are not touched
#   make test          compile tests and static checks, priority cores (CI_CORES in ci/ci.cfg)
#   make test-all      compile tests and static checks, all supported cores (e.g. before a release)
#   make test-virtual  tests with a virtual prototype
#   make test-device   tests with a physical device (set MIOS32_TEST_DEVICE)
#   make upload        the same, as a quick way to bring a code change onto the
#                      MIDIbox: the device tests build project.hex for the core
#                      of the device and upload it with MIOS Studio
.PHONY: test test-all test-virtual test-device upload
test:
	$(MIOS32_PATH)/bin/ci_run_tests.sh --level compile .
test-all:
	$(MIOS32_PATH)/bin/ci_run_tests.sh --level compile --all-cores .
test-virtual:
	$(MIOS32_PATH)/bin/ci_run_tests.sh --level virtual .
test-device:
	$(MIOS32_PATH)/bin/ci_run_tests.sh --level device .
upload:
	@if [ -z "$$MIOS32_TEST_DEVICE" ]; then \
	  echo "ERROR: set MIOS32_TEST_DEVICE to a part of the MIDI port name of your MIDIbox, e.g.:"; \
	  echo "       MIOS32_TEST_DEVICE=\"MIDIbox SEQ V4+\" make upload"; \
	  exit 1; \
	fi
	@if [ ! -d ci/tests/device ]; then \
	  echo "ERROR: this application has no device tests (ci/tests/device), which do the upload"; \
	  exit 1; \
	fi
	$(MIOS32_PATH)/bin/ci_run_tests.sh --level device .

# compiler, flags and sources for editors (bin/vscode_intellisense.sh writes
# compile_commands.json from it, e.g. for IntelliSense of VS Code)
#   make -s print_compile_info
# $(info) prints the flags unchanged (e.g. -DMIOS32_BOARD_STR=\"...\"); the
# sources are relative to the application folder or absolute
.PHONY: print_compile_info
print_compile_info:
	$(info CC=$(CC))
	$(info CPP=$(CPP))
	$(info CFLAGS=$(CFLAGS) -mthumb)
	$(info CPPFLAGS=$(CPPFLAGS) -mthumb)
	$(info C_SOURCE=$(THUMB_SOURCE) $(ARM_SOURCE))
	$(info CPP_SOURCE=$(THUMB_CPP_SOURCE) $(ARM_CPP_SOURCE))
	@:

# review of the application in review/ (purpose, memory, architecture as infographics)
#   make review          show the pre-generated review, no AI needed (REVIEW_OPEN=0: text only)
#   make gen_review      update the measured part (builds all cores, runs all tests, no AI, cheap)
#   make gen_review_all  also let an AI agent rewrite the texts and infographics in review/ai
#                        (costly, on demand; agent: MIOS32_AI_CMD, see $(MIOS32_PATH)/bin/review_gen.sh)
.PHONY: review gen_review gen_review_all
review:
	@$(MIOS32_PATH)/bin/review_show.sh .
gen_review:
	@$(MIOS32_PATH)/bin/review_gen.sh .
gen_review_all:
	@$(MIOS32_PATH)/bin/review_gen.sh --all .


# for use with graphviz and egypt
callgraph: egyptall egypt_tidy egypt_all egypt_project


egyptall: CFLAGS += -dr
egyptall: all

egypt_tidy:
	@rm -fR egypt
	@echo "-------------------------------------------------------------------------------"
	@echo "Generating call graphs in .dot files"
	@echo "-------------------------------------------------------------------------------"
	@mkdir egypt
	@mv *.expand egypt/

egypt_all:
	@perl $(MIOS32_PATH)/etc/egypt/egypt egypt/*.expand > egypt/$(PROJECT).dot


egypt_project: EGYPTFILES = find egypt/*.expand -maxdepth 1 ! -name "mios32_*.expand" ! -name "stm32f10x*.expand" ! -name "usb_*.expand" ! -name "printf-stdarg.c*.expand" ! -name "crt0_STM32x.c*.expand" ! -name "app_lcd.c*.expand" ! -name "heap_*.expand" ! -name "list.c*.expand" ! -name "port.c*.expand" ! -name "queue.c*.expand" ! -name "main.c*.expand"
egypt_project:
	@perl $(MIOS32_PATH)/etc/egypt/egypt `$(EGYPTFILES)` > egypt/$(PROJECT)_NoMIOS.dot


callgraph_convert:
	@$(MIOS32_SHELL) $(MIOS32_PATH)/etc/egypt/dot_output.sh

callgraph_all: callgraph callgraph_convert

callgraph_clean: 
	@rm -fR egypt
