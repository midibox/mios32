// $Id$
/*
 * Local MIOS32 configuration file
 *
 * this file allows to disable (or re-configure) default functions of MIOS32
 * available switches are listed in $MIOS32_PATH/modules/mios32/MIOS32_CONFIG.txt
 *
 */

#ifndef _MIOS32_CONFIG_H
#define _MIOS32_CONFIG_H

// The boot message which is print during startup and returned on a SysEx query
#define MIOS32_LCD_BOOT_MSG_LINE1 "MIDIboxCV V2.001"
#define MIOS32_LCD_BOOT_MSG_LINE2 "(C) 2014 T.Klose"

// define a unique VID/PID for this application
#define MIOS32_USB_PRODUCT_STR  "MIDIboxCV"

// only enable a single USB port by default to avoid USB issue under Win7 64bit
#define MIOS32_USB_MIDI_NUM_PORTS 1


// takes the MIDI OUT mutex, so that the message isn't mixed with MIDI events of other tasks (see app.cpp)
#define DEBUG_MSG APP_SendDebugMessage
#ifdef __cplusplus
extern "C" {
#endif
extern long APP_SendDebugMessage(const char *format, ...);
#ifdef __cplusplus
}
#endif

// reserved memory for FreeRTOS pvPortMalloc function
#define MIOS32_MINIMAL_STACK_SIZE 1500
#define MIOS32_HEAP_SIZE 13*1024


// use 16 DOUT pages
#define MIOS32_SRIO_NUM_DOUT_PAGES 16

// disables the default SRIO scan routine in programming_models/traditional/main.c
// allows to implement an own handler
// -> see app.c, APP_SRIO_*
#define MIOS32_DONT_SERVICE_SRIO_SCAN 1

// increased number of SRs
// (we are not using so many SRs... the intention is to enlarge the SRIO update cycle
// so that an update takes place ca. each 250 uS)
#define MIOS32_SRIO_NUM_SR 32


// for LPC17: simplify allocation of large arrays
#if defined(MIOS32_FAMILY_LPC17xx)
# define AHB_SECTION __attribute__ ((section (".bss_ahb")))
#else
# define AHB_SECTION
#endif


// AIN configuration:

// bit mask to enable channels
//
// Pin mapping on MBHP_CORE_STM32 module:
//   15       14      13     12     11     10      9      8   
// J16.SO  J16.SI  J16.SC J16.RC J5C.A11 J5C.A10 J5C.A9 J5C.A8
//   7        6       5      4      3      2      1       0
// J5B.A7  J5B.A6  J5B.A5 J5B.A4 J5A.A3 J5A.A2 J5A.A1  J5A.A0
//
// Examples:
//   mask 0x000f will enable all J5A channels
//   mask 0x00f0 will enable all J5B channels
//   mask 0x0f00 will enable all J5C channels
//   mask 0x0fff will enable all J5A/B/C channels
// (all channels are disabled by default)
#if defined(MIOS32_FAMILY_STM32F10x) || defined(MIOS32_FAMILY_LPC17xx)
// reduced to 6 pins due to conflict with MIDI OUT3/IN3
#define MIOS32_AIN_CHANNEL_MASK 0x003f
#else
#define MIOS32_AIN_CHANNEL_MASK 0x00ff
#endif

// define the deadband (min. difference to report a change to the application hook)
// typically set to (2^(12-desired_resolution)-1)
// e.g. for a resolution of 7 bit, it's set to (2^(12-7)-1) = (2^5 - 1) = 31
#define MIOS32_AIN_DEADBAND 3

// Normally the ADC channels are converted each mS from the programming
// model (main.c) - optionally this can be skipped with
// #define MIOS32_DONT_SERVICE_AIN 1 in mios32_config.h
// 
// In this case, the MIOS32_AIN_StartConversions() function has to be called
// periodically from the application (e.g. from a timer), and conversion values
// can be retrieved with MIOS32_AIN_PinGet()
#define MIOS32_DONT_SERVICE_AIN 1


// enable ESP8266 support for OSC Server/Client
#define OSC_SERVER_ESP8266_ENABLED 1

// support direct send command
#define ESP8266_TERMINAL_DIRECT_SEND_CMD 1

// AOUT interface: enable calibration for up to 12 octaves
#if !defined(MIOS32_FAMILY_STM32F10x) && !defined(MIOS32_FAMILY_LPC17xx)
#define AOUT_NUM_CALI_POINTS_X 12
#define AOUT_NUM_CALI_POINTS_Y_INTERVAL (12*0x200)
#endif

// Mutex assignments (functions located in tasks.c)
// Order of the mutexes: LCD, SDCARD, MIDIOUT, UIP, MIDIIN, J16 (see tasks.h)
#ifdef __cplusplus
extern "C" {
#endif
extern void APP_MUTEX_SDCARD_Take(void);
extern void APP_MUTEX_SDCARD_Give(void);
extern void APP_MUTEX_MIDIOUT_Take(void);
extern void APP_MUTEX_MIDIOUT_Give(void);
extern void APP_MUTEX_MIDIIN_Take(void);
extern void APP_MUTEX_MIDIIN_Give(void);
extern void APP_MUTEX_J16_Take(void);
extern void APP_MUTEX_J16_Give(void);
#ifdef __cplusplus
}
#endif

#define ESP8266_MUTEX_MIDIOUT_TAKE  { APP_MUTEX_MIDIOUT_Take(); }
#define ESP8266_MUTEX_MIDIOUT_GIVE  { APP_MUTEX_MIDIOUT_Give(); }
#define UIP_TASK_MUTEX_MIDIOUT_TAKE { APP_MUTEX_MIDIOUT_Take(); }
#define UIP_TASK_MUTEX_MIDIOUT_GIVE { APP_MUTEX_MIDIOUT_Give(); }
#define UIP_TASK_MUTEX_MIDIIN_TAKE  { APP_MUTEX_MIDIIN_Take(); }
#define UIP_TASK_MUTEX_MIDIIN_GIVE  { APP_MUTEX_MIDIIN_Give(); }

// the same for the SysEx acknowledge messages of MIOS32 (mios32_midi.c)
#define MIOS32_MIDI_MUTEX_TAKE      { APP_MUTEX_MIDIOUT_Take(); }
#define MIOS32_MIDI_MUTEX_GIVE      { APP_MUTEX_MIDIOUT_Give(); }

// A received OSC message can load or store a patch (SDCARD) and can be forwarded to MIDI OUT,
// therefore the uIP task has to take both mutexes before it handles a received packet
#define UIP_TASK_MIDIOUT_BEFORE_UIP 1
#define UIP_TASK_MUTEX_RECEIVE_TAKE { APP_MUTEX_SDCARD_Take(); }
#define UIP_TASK_MUTEX_RECEIVE_GIVE { APP_MUTEX_SDCARD_Give(); }

// SD Card and ENC28J60 (MBHP_ETH) share the SPI port at J16: only one of them can be accessed
// at the same time. This mutex is always taken last, and only for a single transfer
#define MIOS32_SDCARD_MUTEX_TAKE    { APP_MUTEX_J16_Take(); }
#define MIOS32_SDCARD_MUTEX_GIVE    { APP_MUTEX_J16_Give(); }
#define MIOS32_ENC28J60_MUTEX_TAKE  { APP_MUTEX_J16_Take(); }
#define MIOS32_ENC28J60_MUTEX_GIVE  { APP_MUTEX_J16_Give(); }

// we only need 32 WS2812 LEDs (align this with 
#define WS2812_NUM_LEDS 32

#endif /* _MIOS32_CONFIG_H */
