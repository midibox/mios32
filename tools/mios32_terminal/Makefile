################################################################################
# mios32_terminal: command line version of the MIOS Terminal (see README.md)
#
# MacOS and Linux; needs PortMidi (MacOS: brew install portmidi,
# Debian/Ubuntu: sudo apt install libportmidi-dev).
# Windows: see makefile.win and make.bat (without --server and --send).
#
#   make                build mios32_terminal in this folder
#   make clean          remove the build output
#   make test           build, then check the options that need no core
#                       (--help, --list, --send without a server)
#
# Usage (see README.md):
#   ./mios32_terminal --list
#   ./mios32_terminal --server --in <port> --out <port> &
#   ./mios32_terminal --send "help"
################################################################################

PROGRAM = mios32_terminal

CC ?= cc
CFLAGS ?= -O2 -g
CFLAGS += -Wall -Wextra -Wno-unused-parameter -std=gnu99

# PortMidi via pkg-config, else in the Homebrew or system folders
PM_CFLAGS := $(shell pkg-config --cflags portmidi 2>/dev/null)
PM_LIBS   := $(shell pkg-config --libs portmidi 2>/dev/null)
ifeq ($(PM_LIBS),)
  BREW_PREFIX := $(shell brew --prefix 2>/dev/null)
  ifneq ($(BREW_PREFIX),)
    PM_CFLAGS := -I$(BREW_PREFIX)/include
    PM_LIBS   := -L$(BREW_PREFIX)/lib
  endif
  PM_LIBS += -lportmidi
endif

ifeq ($(shell uname -s),Darwin)
  LIBS = $(PM_LIBS) -framework CoreMIDI -framework CoreFoundation -framework CoreAudio
else
  LIBS = $(PM_LIBS) -lpthread
endif

.PHONY: all clean test

all: $(PROGRAM)

$(PROGRAM): main.c Makefile
	$(CC) $(CFLAGS) $(PM_CFLAGS) main.c -o $@ $(LIBS)

clean:
	rm -rf $(PROGRAM) $(PROGRAM).dSYM *.o

test: $(PROGRAM)
	@./$(PROGRAM) --help > /dev/null && echo "ok: --help"
	@./$(PROGRAM) --list > /dev/null && echo "ok: --list"
	@./$(PROGRAM) --send --socket /tmp/mios32_terminal_test_$$$$.sock help 2> /dev/null; \
	  rc=$$?; [ $$rc -eq 3 ] && echo "ok: --send without server (exit code 3)" || { echo "FAILED: --send without server: exit code $$rc"; exit 1; }
