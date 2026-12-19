// $Id$
/*
 * MIDIbox SEQ MIDI Terminal
 *
 * ==========================================================================
 *
 *  Copyright (C) 2010 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
// Include files
/////////////////////////////////////////////////////////////////////////////

#include <mios32.h>
#include <string.h>

#include <seq_midi_out.h>
#include <seq_bpm.h>
#include <blm_scalar_master.h>
#include <ff.h>

#include <aout.h>
#include <app_lcd.h>

#include "tasks.h"

#include "app.h"
#include "seq_terminal.h"


#include "seq_core.h"
#include "seq_cc.h"
#include "seq_layer.h"
#include "seq_par.h"
#include "seq_trg.h"
#include "seq_record.h"
#include "seq_midi_port.h"
#include "seq_midi_router.h"
#include "seq_blm.h"
#include "seq_song.h"
#include "seq_mixer.h"
#include "seq_pattern.h"
#include "seq_hwcfg.h"
#include "seq_tpd.h"
#include "seq_lcd_logo.h"

#include "file.h"
#include "seq_file.h"
#include "seq_file_b.h"
#include "seq_file_s.h"
#include "seq_file_m.h"
#include "seq_file_g.h"
#include "seq_file_c.h"
#include "seq_file_t.h"
#include "seq_file_gc.h"
#include "seq_file_bm.h"
#include "seq_file_presets.h"
#include "seq_file_hw.h"

#include "seq_ui.h"

#include "seq_statistics.h"

#if !defined(MIOS32_FAMILY_EMULATION)
#include "uip_terminal.h"

extern void vPortMallocDebugInfo(void);
#endif


/////////////////////////////////////////////////////////////////////////////
// Local defines
/////////////////////////////////////////////////////////////////////////////

#define STRING_MAX 100 // recommended size for file transfers via FILE_BrowserHandler()


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

static char line_buffer[STRING_MAX];
static u16 line_ix;

typedef enum {
  UPLOADING_FILE_NONE,
  UPLOADING_FILE_HW,
  UPLOADING_FILE_C,
  UPLOADING_FILE_GC,
  UPLOADING_FILE_G,
  UPLOADING_FILE_BM,
  UPLOADING_FILE_PRESETS,
} uploading_file_t;

static uploading_file_t uploading_file;

/////////////////////////////////////////////////////////////////////////////
// Local prototypes
/////////////////////////////////////////////////////////////////////////////

static s32 TERMINAL_ParseFilebrowser(mios32_midi_port_t port, char byte);

static s32 TERMINAL_BrowserUploadCallback(char *filename);
static s32 TERMINAL_ParseAI(void *_output_function, char **brkt);


/////////////////////////////////////////////////////////////////////////////
// Initialisation
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_TERMINAL_Init(u32 mode)
{
  // install the callback function which is called on incoming characters from MIOS Terminal
  MIOS32_MIDI_DebugCommandCallback_Init(SEQ_TERMINAL_Parse);

  // install the callback function which is called on incoming characters from MIOS Filebrowser
  MIOS32_MIDI_FilebrowserCommandCallback_Init(TERMINAL_ParseFilebrowser);

  // clear line buffer
  line_buffer[0] = 0;
  line_ix = 0;

  // for file autoload
  uploading_file = 0;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// help function which parses a decimal or hex value
// returns >= 0 if value is valid
// returns -1 if value is invalid
/////////////////////////////////////////////////////////////////////////////
static s32 get_dec(char *word)
{
  if( word == NULL )
    return -1;

  char *next;
  long l = strtol(word, &next, 0);

  if( word == next )
    return -1;

  return l; // value is valid
}


/////////////////////////////////////////////////////////////////////////////
// help function which parses for on or off
// returns 0 if 'off', 1 if 'on', -1 if invalid
/////////////////////////////////////////////////////////////////////////////
static s32 get_on_off(char *word)
{
  if( strcmp(word, "on") == 0 )
    return 1;

  if( strcmp(word, "off") == 0 )
    return 0;

  return -1;
}


/////////////////////////////////////////////////////////////////////////////
// Parser
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_TERMINAL_Parse(mios32_midi_port_t port, char byte)
{
  // temporary change debug port (will be restored at the end of this function)
  mios32_midi_port_t prev_debug_port = MIOS32_MIDI_DebugPortGet();
  MIOS32_MIDI_DebugPortSet(port);

  if( byte == '\r' ) {
    // ignore
  } else if( byte == '\n' ) {
    if( line_ix >= STRING_MAX ) {
      // the line was too long: don't execute the truncated command
      if( strncmp(line_buffer, "ai ", 3) == 0 )
	APP_SendDebugMessage("#end error command too long (max. %d characters)", STRING_MAX-1);
      else
	APP_SendDebugMessage("ERROR: command too long (max. %d characters) - ignored!", STRING_MAX-1);
    } else {
      SEQ_TERMINAL_ParseLine(line_buffer, APP_SendDebugMessage);
    }
    line_ix = 0;
    line_buffer[line_ix] = 0;
  } else if( line_ix < (STRING_MAX-1) ) {
    line_buffer[line_ix++] = byte;
    line_buffer[line_ix] = 0;
  } else {
    line_ix = STRING_MAX; // marks an overflow (nothing is written at this index)
  }

  // restore debug port
  MIOS32_MIDI_DebugPortSet(prev_debug_port);

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Parser for Filebrowser
/////////////////////////////////////////////////////////////////////////////
s32 TERMINAL_ParseFilebrowser(mios32_midi_port_t port, char byte)
{
  if( byte == '\r' ) {
    // ignore
  } else if( byte == '\n' ) {
    // for the auto-load function
    FILE_BrowserUploadCallback_Init(TERMINAL_BrowserUploadCallback);

    MUTEX_MIDIOUT_TAKE;
    MUTEX_SDCARD_TAKE;
    FILE_BrowserHandler(port, line_buffer);
    MUTEX_SDCARD_GIVE;
    MUTEX_MIDIOUT_GIVE;
    line_ix = 0;
    line_buffer[line_ix] = 0;
  } else if( line_ix < (STRING_MAX-1) ) {
    line_buffer[line_ix++] = byte;
    line_buffer[line_ix] = 0;
  }

  return 0; // no error
}

/////////////////////////////////////////////////////////////////////////////
//! For the auto-load function
/////////////////////////////////////////////////////////////////////////////
static s32 TERMINAL_BrowserUploadCallback(char *filename)
{
  if( filename ) {
    size_t len = strlen(filename);

    // check for various filenames
    uploading_file = UPLOADING_FILE_NONE;
    if( strcasecmp(filename, "/mbseq_hw.v4") == 0 )
      uploading_file = UPLOADING_FILE_HW;
    if( strcasecmp(filename, "/mbseq_hw.v4l") == 0 )
      uploading_file = UPLOADING_FILE_HW;
    else if( strcasecmp(filename, "/mbseq_c.v4") == 0 )
      uploading_file = UPLOADING_FILE_C;
    else if( strcasecmp(filename, "/mbseq_gc.v4") == 0 )
      uploading_file = UPLOADING_FILE_GC;
    else if( strcasecmp(filename, "/mbseq_g.v4") == 0 )
      uploading_file = UPLOADING_FILE_G;
    else if( strcasecmp(filename, "/mbseq_bm.v4") == 0 )
      uploading_file = UPLOADING_FILE_BM;
    else if( strcasecmp(filename, "/presets/") == 0 &&
	     filename[len-4] == '.' &&
	     (filename[len-3] == 'v' || filename[len-3] == 'V') &&
	     (filename[len-2] == '4') &&
	     (filename[len-1] == 'p' || filename[len-1] == 'P')
	     )
      uploading_file = UPLOADING_FILE_PRESETS;
  } else {
    switch( uploading_file ) {

    case UPLOADING_FILE_HW: {
      DEBUG_MSG("AUTOLOAD '/MBSEQ_HW.V4'\n");
      SEQ_HWCFG_Init(0);
      SEQ_FILE_HW_Init(0);
      SEQ_FILE_HW_Load();      
    } break;

    case UPLOADING_FILE_C: {
      DEBUG_MSG("AUTOLOAD 'MBSEQ_C.V4'\n");
      SEQ_FILE_C_Load(seq_file_session_name);
    } break;

    case UPLOADING_FILE_GC: {
      DEBUG_MSG("AUTOLOAD '/MBSEQ_GC.V4'\n");
      SEQ_FILE_GC_Load();
    } break;

    case UPLOADING_FILE_G: {
      DEBUG_MSG("AUTOLOAD 'MBSEQ_G.V4'\n");
      SEQ_FILE_G_Load(seq_file_session_name);
    } break;

    case UPLOADING_FILE_BM: {
      DEBUG_MSG("AUTOLOAD 'MBSEQ_BM.V4'\n");
      SEQ_FILE_BM_Load(seq_file_session_name, 1); // global
      SEQ_FILE_BM_Load(seq_file_session_name, 0); // session
    } break;

    case UPLOADING_FILE_PRESETS: {
      DEBUG_MSG("AUTOLOAD 'PRESETS/*.V4P'\n");
      SEQ_FILE_PRESETS_Load();
    } break;

    }
  }

  return 0; // no error
}

/////////////////////////////////////////////////////////////////////////////
// Parser for a complete line - also used by shell.c for telnet
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_TERMINAL_ParseLine(char *input, void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *brkt;
  char *parameter;

  MUTEX_MIDIOUT_TAKE;

#if !defined(MIOS32_DONT_USE_OSC)
#if !defined(MIOS32_FAMILY_EMULATION)
  if( UIP_TERMINAL_ParseLine(input, _output_function) >= 1 )
    return 0; // command parsed by UIP Terminal
#endif
#endif

#if !defined(MIOS32_FAMILY_EMULATION)
#if !defined(MIOS32_DONT_USE_AOUT)
  if( AOUT_TerminalParseLine(input, _output_function) >= 1 )
    return 0; // command parsed
#endif
#endif

#ifdef MIOS32_LCD_universal
  if( APP_LCD_TerminalParseLine(input, _output_function) >= 1 )
    return 0; // command parsed
#endif

  MUTEX_MIDIOUT_GIVE;

  if( (parameter = strtok_r(line_buffer, separators, &brkt)) ) {
    if( strcmp(parameter, "help") == 0 ) {
      SEQ_TERMINAL_PrintHelp(out);
    } else if( strcmp(parameter, "system") == 0 ) {
      SEQ_TERMINAL_PrintSystem(out);
    } else if( strcmp(parameter, "memory") == 0 ) {
      // new: expert option (therefore not documented in help page):
      // "memory <from-address> <to-address> dumps any memory region (not protected against bus errors - potential hard fault!)
      char *arg;
      if( (arg = strtok_r(NULL, separators, &brkt)) ) {
	int begin_addr = get_dec(arg);
	int end_addr = -1;

	if( (arg = strtok_r(NULL, separators, &brkt)) ) {
	  end_addr = get_dec(arg);
	}

	if( begin_addr == -1 || end_addr == -1 ) {
	  out("SYNTAX: memory <begin-addr> <end-addr>");
	} else if( begin_addr > end_addr ) {
	  out("ERROR: end address has to be greater equal the start address");
	} else {
	  u32 size = end_addr - begin_addr;
	  if( size > 0x10000 ) {
	    out("ERROR: it isn't recommended to dump more than 64k at once!");
	  } else {
	    u8 *ptr = (u8 *)begin_addr;
	    MIOS32_MIDI_SendDebugHexDump(ptr, size);
	  }
	}
      }	else {
	SEQ_TERMINAL_PrintMemoryInfo(out);
      }
    } else if( strcmp(parameter, "sdcard") == 0 ) {
      SEQ_TERMINAL_PrintSdCardInfo(out);
    } else if( strcmp(parameter, "sdcard_format") == 0 ) {
      if( !brkt || strcasecmp(brkt, "yes, I'm sure") != 0 ) {
	out("ATTENTION: this command will format your SD Card!!!");
	out("           ALL DATA WILL BE DELETED FOREVER!!!");
	out("           Check the current content with the 'sdcard' command");
	out("           Create a backup on your computer if necessary!");
	out("To start formatting, please enter: sdcard_format yes, I'm sure");
	if( brkt ) {
	  out("('%s' wasn't the right \"password\")", brkt);
	}
      } else {
#if !defined(MIOS32_FAMILY_EMULATION)
	MUTEX_SDCARD_TAKE;
	out("Formatting SD Card...");
	FRESULT res;
	if( (res=f_mkfs(0,0,0)) != FR_OK ) {
	  out("Formatting failed with error code: %d!", res);
	} else {
	  out("...with success!");
#ifdef MBSEQV4L    
	  out("Please upload your MBSEQ_HW.V4L file with the MIOS Filebrowser now!");
#else
	  out("Please upload your MBSEQ_HW.V4 file with the MIOS Filebrowser now!");
#endif
	  out("Thereafter enter 'reset' to restart the application.");
	}
	MUTEX_SDCARD_GIVE;
#else
	out("Not in emulation...!");
#endif
      }
    } else if( strcmp(parameter, "global") == 0 ) {
      SEQ_TERMINAL_PrintGlobalConfig(out);
    } else if( strcmp(parameter, "bookmarks") == 0 ) {
      SEQ_TERMINAL_PrintBookmarks(out);
    } else if( strcmp(parameter, "config") == 0 ) {
      SEQ_TERMINAL_PrintSessionConfig(out);
    } else if( strcmp(parameter, "tracks") == 0 ) {
      SEQ_TERMINAL_PrintTracks(out);
    } else if( strcmp(parameter, "track") == 0 ) {
      char *arg;
      if( (arg = strtok_r(NULL, separators, &brkt)) ) {
	int track = get_dec(arg);
	if( track < 1 || track > SEQ_CORE_NUM_TRACKS ) {
	  out("Wrong track number %d - expected track 1..%d\n", track, SEQ_CORE_NUM_TRACKS);
	} else {
	  SEQ_TERMINAL_PrintTrack(out, track-1);
	}
      } else {
	out("Please specify track, e.g. \"track 1\"");
      }
    } else if( strcmp(parameter, "mixer") == 0 ) {
      SEQ_TERMINAL_PrintCurrentMixerMap(out);
    } else if( strcmp(parameter, "song") == 0 ) {
      SEQ_TERMINAL_PrintCurrentSong(out);
    } else if( strcmp(parameter, "grooves") == 0 ) {
      SEQ_TERMINAL_PrintGrooveTemplates(out);
    } else if( strcmp(parameter, "msd") == 0 ) {
      out("Mass Storage Device Mode not supported by this application!");
    } else if( strcmp(parameter, "tpd") == 0 ) {
      SEQ_TPD_PrintString(brkt); // easter egg ;-)
#ifndef MBSEQV4L
    } else if( strcmp(parameter, "lcd") == 0 ) {
      SEQ_LCD_LOGO_ScreenSaver_Disable(); // ensure that screen saver disabled
      SEQ_UI_Msg(SEQ_UI_MSG_USER, 2000, "From MIOS Terminal:", brkt); // could be useful?
#endif
    } else if( strcmp(parameter, "set") == 0 ) {
      if( (parameter = strtok_r(NULL, separators, &brkt)) ) {
	if( strcmp(parameter, "router") == 0 ) {
	  char *arg;
	  if( !(arg = strtok_r(NULL, separators, &brkt)) ) {
	    out("Missing node number!");
	  } else {
	    s32 node = get_dec(arg);
	    if( node < 1 || node > SEQ_MIDI_ROUTER_NUM_NODES ) {
	      out("Expecting node number between 1..%d!", SEQ_MIDI_ROUTER_NUM_NODES);
	    } else {
	      node-=1; // user counts from 1

	      if( !(arg = strtok_r(NULL, separators, &brkt)) ) {
		out("Missing input port!");
	      } else {
		mios32_midi_port_t src_port = 0xff;
		int port_ix;
		for(port_ix=0; port_ix<SEQ_MIDI_PORT_InNumGet(); ++port_ix) {
		  // terminate port name at first space
		  char port_name[10];
		  strcpy(port_name, SEQ_MIDI_PORT_InNameGet(port_ix));
		  int i; for(i=0; i<strlen(port_name); ++i) if( port_name[i] == ' ' ) port_name[i] = 0;

		  if( strcmp(arg, port_name) == 0 ) {
		    src_port = SEQ_MIDI_PORT_InPortGet(port_ix);
		    break;
		  }
		}

		if( src_port >= 0xf0 ) {
		  out("Unknown or invalid MIDI input port!");
		} else {

		  char *arg_src_chn;
		  if( !(arg_src_chn = strtok_r(NULL, separators, &brkt)) ) {
		    out("Missing source channel, expecting off, 1..16 or all!");
		  } else {
		    int src_chn = -1;

		    if( strcmp(arg_src_chn, "---") == 0 || strcmp(arg_src_chn, "off") == 0 )
		      src_chn = 0;
		    else if( strcasecmp(arg_src_chn, "all") == 0 )
		      src_chn = 17;
		    else {
		      src_chn = get_dec(arg_src_chn);
		      if( src_chn > 16 )
			src_chn = -1;
		    }

		    if( src_chn < 0 ) {
		      out("Invalid source channel, expecting off, 1..16 or all!");
		    } else {

		      if( !(arg = strtok_r(NULL, separators, &brkt)) ) {
			out("Missing output port!");
		      } else {
			mios32_midi_port_t dst_port = 0xff;
			int port_ix;
			for(port_ix=0; port_ix<SEQ_MIDI_PORT_OutNumGet(); ++port_ix) {
			  // terminate port name at first space
			  char port_name[10];
			  strcpy(port_name, SEQ_MIDI_PORT_OutNameGet(port_ix));
			  int i; for(i=0; i<strlen(port_name); ++i) if( port_name[i] == ' ' ) port_name[i] = 0;

			  if( strcmp(arg, port_name) == 0 ) {
			    dst_port = SEQ_MIDI_PORT_OutPortGet(port_ix);
			    break;
			  }
			}

			if( dst_port >= 0xf0 ) {
			  out("Unknown or invalid MIDI output port!");
			} else {

			  char *arg_dst_chn;
			  if( !(arg_dst_chn = strtok_r(NULL, separators, &brkt)) ) {
			    out("Missing destination channel, expecting off, 1..16 or all!");
			  } else {
			    int dst_chn = -1;

			    if( strcmp(arg_dst_chn, "---") == 0 || strcmp(arg_dst_chn, "off") == 0 )
			      dst_chn = 0;
			    else if( strcasecmp(arg_dst_chn, "all") == 0 )
			      dst_chn = 17;
			    else if( strcasecmp(arg_dst_chn, "trk") == 0 || strcasecmp(arg_dst_chn, "track") == 0 )
			      dst_chn = 18;
			    else if( strcasecmp(arg_dst_chn, "stk") == 0 ||
				     strcasecmp(arg_dst_chn, "strk") == 0 ||
				     strcasecmp(arg_dst_chn, "seltrk") == 0 ||
				     strcasecmp(arg_dst_chn, "seltrack") == 0 ||
				     strcasecmp(arg_dst_chn, "track") == 0 )
			      dst_chn = 19;
			    else {
			      dst_chn = get_dec(arg_dst_chn);
			      if( dst_chn > 16 )
				dst_chn = -1;
			    }

			    if( dst_chn < 0 ) {
			      out("Invalid destination channel, expecting off, 1..16 or all!");
			    } else {
			      //
			      // finally...
			      //
			      seq_midi_router_node_t *n = &seq_midi_router_node[node];
			      n->src_port = src_port;
			      n->src_chn = src_chn;
			      n->dst_port = dst_port;
			      n->dst_chn = dst_chn;

			      out("Changed Node %d to SRC:%s %s  DST:%s %s",
				  node+1,
				  SEQ_MIDI_PORT_InNameGet(SEQ_MIDI_PORT_InIxGet(n->src_port)),
				  arg_src_chn,
				  SEQ_MIDI_PORT_OutNameGet(SEQ_MIDI_PORT_OutIxGet(n->dst_port)),
				  arg_dst_chn);
			    }
			  }
			}
		      }
		    }
		  }
		}
	      }
	    }
	  }
	} else if( strcmp(parameter, "mclk_in") == 0 || strcmp(parameter, "mclk_out") == 0 ) {
	  int mclk_in = strcmp(parameter, "mclk_in") == 0;

	  char *arg;
	  if( !(arg = strtok_r(NULL, separators, &brkt)) ) {
	    out("Missing MIDI clock port!");
	  } else {
	    mios32_midi_port_t mclk_port = 0xff;
	    int port_ix;
	    for(port_ix=0; port_ix<SEQ_MIDI_PORT_ClkNumGet(); ++port_ix) {
	      // terminate port name at first space
	      char port_name[10];
	      strcpy(port_name, SEQ_MIDI_PORT_ClkNameGet(port_ix));
	      int i; for(i=0; i<strlen(port_name); ++i) if( port_name[i] == ' ' ) port_name[i] = 0;

	      if( strcmp(arg, port_name) == 0 ) {
		mclk_port = SEQ_MIDI_PORT_ClkPortGet(port_ix);
		break;
	      }
	    }

	    if( mclk_in && mclk_port >= 0xf0 ) {
	      // extra: allow 'INx' as well
	      if( strncmp(arg, "IN", 2) == 0 && arg[2] >= '1' && arg[2] <= '4' )
		mclk_port = UART0 + (arg[2] - '1');
	    }

	    if( !mclk_in && mclk_port >= 0xf0 ) {
	      // extra: allow 'OUTx' as well
	      if( strncmp(arg, "OUT", 3) == 0 && arg[3] >= '1' && arg[3] <= '4' )
		mclk_port = UART0 + (arg[3] - '1');
	    }

	    if( mclk_port >= 0xf0 ) {
	      out("Unknown or invalid MIDI Clock port!");
	    } else {
	      int on_off = -1;
	      char *arg_on_off;
	      if( !(arg_on_off = strtok_r(NULL, separators, &brkt)) ||
		  (on_off = get_on_off(arg_on_off)) < 0 ) {
		out("Missing 'on' or 'off' after port name!");
	      } else {
		if( mclk_in ) {
		  if( SEQ_MIDI_ROUTER_MIDIClockInSet(mclk_port, on_off) < 0 )
		    out("Failed to set MIDI Clock port %s", arg);
		  else
		    out("Set MIDI Clock for IN port %s to %s\n", arg, arg_on_off);
		} else {
		  if( SEQ_MIDI_ROUTER_MIDIClockOutSet(mclk_port, on_off) < 0 )
		    out("Failed to set MIDI Clock port %s", arg);
		  else
		    out("Set MIDI Clock for OUT port %s to %s\n", arg, arg_on_off);
		}
	      }
	    }
	  }
	} else if( strcmp(parameter, "din_testmode") == 0 ) {
          int on_off = -1;
          if( (parameter = strtok_r(NULL, separators, &brkt)) )
            on_off = get_on_off(parameter);

          if( on_off < 0 ) {
            out("Expecting 'on' or 'off'");
          } else {
            app_din_testmode = on_off;
            out("DIN testmode turned %s", on_off ? "on" : "off");
          }
	} else if( strcmp(parameter, "blm_port") == 0 ) {
	  char *arg;
	  if( !(arg = strtok_r(NULL, separators, &brkt)) ) {
	    out("Please specifify BLM MIDI input port or 'off' to disable BLM!");
	  } else {
	    if( strcmp(arg, "off") == 0 ) {
	      BLM_SCALAR_MASTER_MIDI_PortSet(0, 0x00);
	      out("BLM port has been disabled!");
	    } else {
	      mios32_midi_port_t blm_port = 0xff;
	      int port_ix;
	      for(port_ix=0; port_ix<SEQ_MIDI_PORT_InNumGet(); ++port_ix) {
		// terminate port name at first space
		char port_name[10];
		strcpy(port_name, SEQ_MIDI_PORT_InNameGet(port_ix));
		int i; for(i=0; i<strlen(port_name); ++i) if( port_name[i] == ' ' ) port_name[i] = 0;

		if( strcmp(arg, port_name) == 0 ) {
		  blm_port = SEQ_MIDI_PORT_InPortGet(port_ix);
		  break;
		}
	      }

	      if( blm_port >= 0xf0 ) {
		out("Unknown or invalid BLM input port!");
	      } else {
		BLM_SCALAR_MASTER_MIDI_PortSet(0, blm_port);
		out("BLM port set to %s", SEQ_MIDI_PORT_InNameGet(SEQ_MIDI_PORT_InIxGet(BLM_SCALAR_MASTER_MIDI_PortGet(0))));
	      }
	    }
	  }

	} else if( strcmp(parameter, "rec_quantisation") == 0 ) {
	  char *arg;
	  int value;
	  if( !(arg = strtok_r(NULL, separators, &brkt)) ) {
	    out("Please specify quantisation between 1%%..100%% (default: 10%%, current: %d%%)\n", seq_record_quantize);
	  } else {
	    int len;
	    while( (len=strlen(arg)) && arg[len-1] == '%' ) {
	      arg[len-1] = 0;
	    }

	    if( (value=get_dec(arg)) < 0 || value > 100 ) {
	      out("Quantisation should be between 1%%..100%%!");
	    } else {
	      seq_record_quantize = value;
	      out("Quantisation set to %d%%\n", seq_record_quantize);
	      out("Enter 'store' to save this setting on SD Card.");
	    }
	  }
	} else if( strcmp(parameter, "seq_pattern_log_load_time") == 0 ) {
          int on_off = -1;
          if( (parameter = strtok_r(NULL, separators, &brkt)) )
            on_off = get_on_off(parameter);

          if( on_off < 0 ) {
            out("Expecting 'on' or 'off'");
          } else {
            seq_pattern_log_load_time = on_off;
            out("SEQ_PATTERN Load Time Logging turned %s", on_off ? "on" : "off");
          }
	} else {
	  out("Unknown set parameter: '%s'!", parameter);
	}
      } else {
	out("Missing parameter after 'set'!");
      }
    } else if( strcmp(parameter, "router") == 0 ) {
      SEQ_TERMINAL_PrintRouterInfo(out);
    } else if( strcmp(parameter, "play") == 0 || strcmp(parameter, "start") == 0 ) { // play or start do the same
      SEQ_UI_Button_Play(0);
      out("Sequencer started...");
    } else if( strcmp(parameter, "stop") == 0 ) {
      SEQ_UI_Button_Stop(0);
      out("Sequencer stopped...");
    } else if( strcmp(parameter, "store") == 0 || (strcmp(parameter, "save") == 0 && strlen(brkt) == 0) ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else if( strlen(brkt) ) {
	out("ERROR: use 'save' if you want to store the session under a new name!");
      } else {
	seq_ui_saveall_req = 1;
	out("Storing complete session on SD Card: /SESSIONS/%s\n", seq_file_session_name);
      }
    } else if( strcmp(parameter, "new") == 0 || strcmp(parameter, "saveas") == 0 || strcmp(parameter, "save") == 0 ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else {
	MUTEX_SDCARD_TAKE;

	char *session_dir = brkt;
	u8 new_session = strcmp(parameter, "new") == 0;

	if( !strlen(session_dir) ) {
	  out("Please specifiy a session name!");
	} else {
	  if( strlen(session_dir) > 8 ) {
	    out("Session name '%s' too long, only 8 characters allowed!\n", session_dir);
	  } else if( SEQ_FILE_IsValidSessionName(session_dir) < 1 ) {
	    out("Session name '%s' contains invalid characters!!\n", session_dir);
	  } else {
	    s32 status;
	    char path[30];
	    sprintf(path, "%s/%s", SEQ_FILE_SESSION_PATH, session_dir);
	    status = FILE_DirExists(path);
	    if( status < 0 ) {
	      out("SD Card Error %d (FatFs: D%3d)\n", status, file_dfs_errno);
	    } else if( status >= 1 ) {
	      out("The session '%s' already exists, please delete it first!\n", session_dir);
	    } else if( !new_session && SEQ_FILE_SaveAllFiles() < 0 ) {
	      out("Failed to store session on SD Card: /SESSIONS/%s\n", seq_file_session_name);
	    } else {

	      FILE_MakeDir(SEQ_FILE_SESSION_PATH);
	      FILE_MakeDir(path); // create directory
	      status = FILE_DirExists(path);
	      if( status < 1 ) {
		out("Failed to create new session (Error code %d, FatFs: D%3d)\n", status, file_dfs_errno);
	      } else {
		if( (status=SEQ_FILE_CreateSession(session_dir, new_session)) < 0 ) {
		  out("Failed to create new session during final call (Error code %d, FatFs: D%3d)\n", status, file_dfs_errno);
		} else {
		  if( new_session ) {
		    out("Creating new session '%s' - please wait, this can take a while!!!\n", session_dir);
		  } else {
		    out("Copy current session to '%s' - please wait, this can take a while!!!\n", session_dir);
		  }
		}
	      }
	    }
	  }
	}

	MUTEX_SDCARD_GIVE;
      }
    } else if( strcmp(parameter, "open") == 0 || strcmp(parameter, "load") == 0 ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else {
	MUTEX_SDCARD_TAKE;
	char *session_dir = brkt;

	if( !strlen(session_dir) ) {
	  out("Please specifiy a session name!");
	} else {
	  char path[30];
	  sprintf(path, "%s/%s", SEQ_FILE_SESSION_PATH, session_dir);

	  s32 status = FILE_DirExists(path);
	  if( status < 0 ) {
	    out("SD Card Error %d (FatFs: D%3d)\n", status, file_dfs_errno);
	  } else if( status < 1 ) {
	    out("The session '%s' doesn't exist!\n", session_dir);
	  } else {
	    // remember previous session and switch to new name
	    char prev_session_name[13];
	    strcpy(prev_session_name, seq_file_session_name);
	    strcpy(seq_file_session_name, session_dir);

	    // try to load files
	    status = SEQ_FILE_LoadAllFiles(0); // excluding HW config

	    if( status < 0 ) {
	      // session invalid - switch back to previous one!
	      strcpy(seq_file_session_name, prev_session_name);
	      out("The session '%s' is invalid!\n", session_dir);
	    } else {
	      out("Changed to session '%s'\n", session_dir);

	      // store session name
	      status |= SEQ_FILE_StoreSessionName();
	    }
	  }
	}
	MUTEX_SDCARD_GIVE;
      }
    } else if( strcmp(parameter, "delete") == 0 ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else {
	MUTEX_SDCARD_TAKE;
	char *session_dir = brkt;

	if( !strlen(session_dir) ) {
	  out("Please specifiy a session name!");
	} else {
	  char path[30];
	  sprintf(path, "%s/%s", SEQ_FILE_SESSION_PATH, session_dir);

	  s32 status = FILE_DirExists(path);
	  if( status < 0 ) {
	    out("SD Card Error %d (FatFs: D%3d)\n", status, file_dfs_errno);
	  } else if( status < 1 ) {
	    out("The session '%s' doesn't exist!\n", session_dir);
	  } else if( strcasecmp(session_dir, seq_file_session_name) == 0 ) {
	    out("This is the active session! It can't be deleted!");
	  } else if( strcasecmp(session_dir, "default") == 0 ) {
	    out("The default session can't be deleted!");
	  } else if( (status=SEQ_FILE_DeleteSession(session_dir)) < 0 ) {
	    out("ERROR: delete %s failed!\n", session_dir);
	  }
	}
	MUTEX_SDCARD_GIVE;
      }
    } else if( strcmp(parameter, "backup") == 0 ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else {
	MUTEX_SDCARD_TAKE;
	portENTER_CRITICAL();
	u8 max_depth = 3;
	FILE_BackupDiskAutoName(max_depth);
	portEXIT_CRITICAL();
	MUTEX_SDCARD_GIVE;
      }
    } else if( strcmp(parameter, "dbg_record") == 0 ) {
      SEQ_RECORD_DebugActiveNotes();
    } else if( strcmp(parameter, "session") == 0 ) {
      out("Current session: %s", seq_file_session_name);
    } else if( strcmp(parameter, "sessions") == 0 ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else {
	MUTEX_SDCARD_TAKE;
	s32 status = 0;
	DIR di;
	FILINFO de;

	if( f_opendir(&di, SEQ_FILE_SESSION_PATH) != FR_OK ) {
	  out("ERROR: the %s directory doesn't exist!", SEQ_FILE_SESSION_PATH);
	} else {
	  int num_dirs = 0;
	  while( status == 0 && f_readdir(&di, &de) == FR_OK && de.fname[0] != 0 ) {
	    if( de.fname[0] && de.fname[0] != '.' && (de.fattrib & AM_DIR) && !(de.fattrib & AM_HID) ) {
	      ++num_dirs;

	      out("Session #%3d: %s", num_dirs, de.fname);
	    }
	  }
	  if( num_dirs < 1 ) {
	    out("No session found!");
	  } else if( num_dirs < 2 ) {
	    out("%d session found!", num_dirs);
	  } else {
	    out("%d sessions found!", num_dirs);
	  }
	}
	MUTEX_SDCARD_GIVE;
      }
    } else if( strcmp(parameter, "restore") == 0 ) {
      if( seq_ui_backup_req || seq_ui_format_req ) {
	out("Ongoing session creation - please wait!");
      } else if( strlen(brkt) ) {
	out("ERROR: use 'open' if you want to load a specific session!");
      } else {
	MUTEX_SDCARD_TAKE;
	if( SEQ_FILE_LoadAllFiles(1) < 0 ) {
	  out("Failed to restore session from SD Card: /SESSIONS/%s\n", seq_file_session_name);
	} else {
	  out("Restored complete session from SD Card: /SESSIONS/%s\n", seq_file_session_name);
	}
	MUTEX_SDCARD_GIVE;
      }
#ifndef MBSEQV4L
    } else if( strcmp(parameter, "screen_saver") == 0 ) {
      SEQ_LCD_LOGO_ScreenSaver_Enable();
      if( seq_lcd_logo_screensaver_delay ) {
	out("Screen Saver activated.");
      } else {
	out("Screen Saver has been disabled in UTIL->OPT - please set delay to >= 1 minute!");
      }
#endif
    } else if( strcmp(parameter, "ai") == 0 ) {
      TERMINAL_ParseAI(out, &brkt);
    } else if( strcmp(parameter, "reset") == 0 ) {
      MIOS32_SYS_Reset();
    } else {
      out("Unknown command - type 'help' to list available commands!");
    }
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Commands for AI assistants and scripts: "ai ..."
// The output is machine-readable (key=value), every reply ends with the line
// "#end ok" or "#end error <reason>" (tools/mios32_terminal --send --end).
// Each line stays below 100 characters (limit of APP_SendDebugMessage).
// The protocol is described in .claude/skills/seq-compose/SKILL.md;
// change AI_PROTOCOL_VERSION with each incompatible change.
/////////////////////////////////////////////////////////////////////////////

#define AI_PROTOCOL_VERSION 1

static const char ai_par_type_names[SEQ_PAR_NUM_TYPES][12] = {
  "none", "note", "chord1", "velocity", "length", "cc", "pitchbend", "probability",
  "delay", "roll", "roll2", "progchange", "nth1", "nth2", "chord2", "aftertouch",
  "root", "scale", "chord3", "ctrl"
};

static const char ai_trg_type_names[SEQ_TRG_ASG_NUM][13] = {
  "gate", "accent", "roll", "glide", "skip", "random_gate", "random_value", "no_fx", "roll_gate"
};

static const char ai_event_mode_names[5][9] = { "note", "chord", "cc", "drum", "combined" };
static const char ai_play_mode_names[4][12] = { "off", "normal", "transpose", "arpeggiator" };
static const char ai_direction_names[7][16] = {
  "forward", "backward", "pingpong", "pendulum", "random_dir", "random_step", "random_dir_step"
};

// copies max. len characters of a name, without the spaces at both ends
static char *ai_trim(char *dst, const char *src, int len)
{
  int i;
  while( len > 0 && *src == ' ' ) {
    ++src;
    --len;
  }
  for(i=0; i<len && src[i]; ++i)
    dst[i] = src[i];
  while( i > 0 && dst[i-1] == ' ' )
    --i;
  dst[i] = 0;
  return dst;
}

// a track number 1..16, returns 0..15 or -1
static s32 ai_get_track(char *word)
{
  s32 track = get_dec(word);
  return (track >= 1 && track <= SEQ_CORE_NUM_TRACKS) ? (track - 1) : -1;
}

// a layer letter A..P, returns 0..15 or -1
static s32 ai_get_layer(char *word)
{
  if( word == NULL || word[1] != 0 )
    return -1;
  if( word[0] >= 'A' && word[0] <= 'P' )
    return word[0] - 'A';
  if( word[0] >= 'a' && word[0] <= 'p' )
    return word[0] - 'a';
  return -1;
}

// the names of the trigger types assigned to a trigger layer, e.g. "gate,accent"
static void ai_trg_layer_types(u8 track, u8 trg_layer, char *buffer, int size)
{
  unsigned long long asg = seq_cc_trk[track].trg_assignments.ALL;
  int i;

  buffer[0] = 0;
  for(i=0; i<SEQ_TRG_ASG_NUM; ++i) {
    if( ((asg >> (4*i)) & 0xf) == (trg_layer+1) &&
	strlen(buffer) + strlen(ai_trg_type_names[i]) + 2 <= size ) {
      if( buffer[0] )
	strcat(buffer, ",");
      strcat(buffer, ai_trg_type_names[i]);
    }
  }
  if( !buffer[0] )
    strcpy(buffer, "none");
}

static s32 ai_info(void *_output_function, s32 track)
{
  void (*out)(char *format, ...) = _output_function;
  seq_cc_trk_t *tcc = &seq_cc_trk[track];
  u8 drum_mode = tcc->event_mode == SEQ_EVENT_MODE_Drum;
  int bpm10 = (int)(SEQ_BPM_EffectiveGet() * 10.0 + 0.5);
  char buffer[84];
  int i;

  out("ai v%d", AI_PROTOCOL_VERSION);
  out("bpm=%d.%d running=%d selected=%d", bpm10 / 10, bpm10 % 10, SEQ_BPM_IsRunning() ? 1 : 0,
      SEQ_UI_VisibleTrackGet() + 1);
  for(i=0; i<SEQ_CORE_NUM_GROUPS; ++i) {
    seq_pattern_t p = seq_pattern[i];
    out("group=%d pattern=%d:%c%d name=%s", i+1, p.bank+1, (p.lower ? 'a' : 'A') + p.group, p.num+1,
	ai_trim(buffer, SEQ_PATTERN_NameGet(i), 20));
  }

  out("track=%d group=%d mode=%s event=%s port=%s chn=%d muted=%d",
      track+1, track/4 + 1,
      ai_play_mode_names[tcc->playmode & 3],
      ai_event_mode_names[(tcc->event_mode < 5) ? tcc->event_mode : 0],
      SEQ_MIDI_PORT_OutNameGet(SEQ_MIDI_PORT_OutIxGet(tcc->midi_port)),
      tcc->midi_chn + 1,
      (seq_core_trk_muted & (1 << track)) ? 1 : 0);
  out("steps=%d length=%d loop=%d pos=%d dir=%s",
      SEQ_PAR_NumStepsGet(track), tcc->length + 1, tcc->loop + 1, seq_core_trk[track].step + 1,
      ai_direction_names[(tcc->dir_mode < 7) ? tcc->dir_mode : 0]);
  out("step_ticks=%d triplets=%d transpose=%d octave=%d",
      (tcc->clkdiv.value + 1) * (tcc->clkdiv.TRIPLETS ? 4 : 6), tcc->clkdiv.TRIPLETS ? 1 : 0,
      (tcc->transpose_semi >= 8) ? (tcc->transpose_semi - 16) : tcc->transpose_semi,
      (tcc->transpose_oct >= 8) ? (tcc->transpose_oct - 16) : tcc->transpose_oct);
  out("par_layers=%d trg_layers=%d instruments=%d",
      SEQ_PAR_NumLayersGet(track), SEQ_TRG_NumLayersGet(track), SEQ_PAR_NumInstrumentsGet(track));

  if( !drum_mode )
    out("name=%s", ai_trim(buffer, seq_core_trk[track].name, 80));

  for(i=0; i<SEQ_PAR_NumLayersGet(track); ++i) {
    seq_par_layer_type_t type = SEQ_PAR_AssignmentGet(track, i);
    const char *name = (type < SEQ_PAR_NUM_TYPES) ? ai_par_type_names[type] : "none";
    if( !drum_mode && type == SEQ_PAR_Type_CC ) {
      u8 cc = tcc->lay_const[1*16 + i];
      if( cc >= 0x80 )
	out("par %c=%s cc=off", 'A'+i, name);
      else
	out("par %c=%s cc=%d", 'A'+i, name, cc);
    } else {
      out("par %c=%s", 'A'+i, name);
    }
  }

  for(i=0; i<SEQ_TRG_NumLayersGet(track); ++i) {
    ai_trg_layer_types(track, i, buffer, sizeof(buffer));
    out("trg %c=%s", 'A'+i, buffer);
  }

  if( drum_mode ) {
    for(i=0; i<SEQ_PAR_NumInstrumentsGet(track); ++i) {
      out("inst=%d note=%d vel=%d vel_accent=%d name=%s", i+1,
	  tcc->lay_const[0*16 + i], tcc->lay_const[1*16 + i], tcc->lay_const[2*16 + i],
	  ai_trim(buffer, &seq_core_trk[track].name[5*i], 5));
    }
  }

  out("#end ok");
  return 0;
}

// prints the steps first..last (0..) of a layer, 16 per line
static void ai_get_layer_steps(void *_output_function, u8 track, u8 is_trg, u8 layer, u8 instrument, int first, int last)
{
  void (*out)(char *format, ...) = _output_function;
  char line[100];
  char types[40];
  int step;

  if( is_trg ) {
    ai_trg_layer_types(track, layer, types, sizeof(types));
  } else {
    seq_par_layer_type_t type = SEQ_PAR_AssignmentGet(track, layer);
    strcpy(types, (type < SEQ_PAR_NUM_TYPES) ? ai_par_type_names[type] : "none");
  }

  for(step=first; step<=last; step+=16) {
    int end = (step + 15 < last) ? (step + 15) : last;
    int len = sprintf(line, "%s %c i%d %s %d-%d:", is_trg ? "trg" : "par", 'A'+layer, instrument+1,
		      types, step+1, end+1);
    int s;
    for(s=step; s<=end; ++s) {
      if( is_trg )
	len += sprintf(&line[len], " %d", SEQ_TRG_Get(track, s, layer, instrument) ? 1 : 0);
      else
	len += sprintf(&line[len], " %d", SEQ_PAR_Get(track, s, layer, instrument));
    }
    out("%s", line);
  }
}

// ai get <track> [par|trg <layer>] [<from>-<to>] [i<instrument>]
static s32 ai_get(void *_output_function, s32 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *word;
  int is_trg = -1; // -1: all layers
  int layer = 0;
  int instrument = -1; // -1: all instruments
  int num_steps = SEQ_PAR_NumStepsGet(track);
  int first = 0;
  int last = seq_cc_trk[track].length;
  int num_instruments = SEQ_PAR_NumInstrumentsGet(track);

  while( (word = strtok_r(NULL, separators, brkt)) ) {
    if( strcmp(word, "par") == 0 || strcmp(word, "trg") == 0 ) {
      is_trg = word[0] == 't';
      if( (layer = ai_get_layer(strtok_r(NULL, separators, brkt))) < 0 ) {
	out("#end error layer: expected A..P");
	return -1;
      }
    } else if( word[0] == 'i' ) {
      instrument = get_dec(&word[1]) - 1;
      if( instrument < 0 || instrument >= num_instruments ) {
	out("#end error instrument: expected i1..i%d", num_instruments);
	return -1;
      }
    } else {
      char *to = strchr(word, '-');
      first = get_dec(word) - 1;
      last = to ? (get_dec(to+1) - 1) : first;
      if( first < 0 || last < first || last >= num_steps ) {
	out("#end error steps: expected <from>-<to> within 1-%d", num_steps);
	return -1;
      }
    }
  }

  if( is_trg >= 0 && layer >= (is_trg ? SEQ_TRG_NumLayersGet(track) : SEQ_PAR_NumLayersGet(track)) ) {
    out("#end error layer: the track has %d %s layers", is_trg ? SEQ_TRG_NumLayersGet(track) : SEQ_PAR_NumLayersGet(track),
	is_trg ? "trg" : "par");
    return -1;
  }
  if( last >= num_steps )
    last = num_steps - 1;

  {
    int i;
    for(i=0; i<num_instruments; ++i) {
      if( instrument >= 0 && i != instrument )
	continue;
      if( is_trg >= 0 ) {
	ai_get_layer_steps(out, track, is_trg, layer, i, first, last);
      } else {
	int l;
	for(l=0; l<SEQ_PAR_NumLayersGet(track); ++l)
	  ai_get_layer_steps(out, track, 0, l, i, first, last);
	for(l=0; l<SEQ_TRG_NumLayersGet(track); ++l)
	  ai_get_layer_steps(out, track, 1, l, i, first, last);
      }
    }
  }

  out("#end ok");
  return 0;
}

// V4: the undo buffer of the UTIL page (not on LPC17, there SEQ_UI_UTIL_UndoUpdate returns -1)
// V4 Lite has a different undo (SD card files of the selected tracks): not used here
#ifndef MBSEQV4L
# define AI_UNDO 1
#else
# define AI_UNDO 0
#endif

// a name of a table of fixed-size strings, returns the index or -1
static s32 ai_find_name(const char *names, int stride, int num, const char *word)
{
  int i;
  for(i=0; i<num; ++i)
    if( strcmp(&names[i*stride], word) == 0 )
      return i;
  return -1;
}

// parses "par|trg <layer>", returns 0 or -1 (error printed)
static s32 ai_parse_layer(void *_output_function, u8 track, char **brkt, u8 *is_trg, u8 *layer)
{
  void (*out)(char *format, ...) = _output_function;
  char *word = strtok_r(NULL, " \t", brkt);
  s32 l, num;

  if( word == NULL || (strcmp(word, "par") != 0 && strcmp(word, "trg") != 0) ) {
    out("#end error expected par or trg");
    return -1;
  }
  *is_trg = word[0] == 't';
  num = *is_trg ? SEQ_TRG_NumLayersGet(track) : SEQ_PAR_NumLayersGet(track);
  if( (l = ai_get_layer(strtok_r(NULL, " \t", brkt))) < 0 || l >= num ) {
    out("#end error layer: the track has %d %s layers (A..%c)", num, *is_trg ? "trg" : "par", 'A'+num-1);
    return -1;
  }
  *layer = l;
  return 0;
}

// ai set <track> par|trg <layer> <step> [i<inst>] <value> ...
static s32 ai_set(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  u8 values[64];
  int num_values = 0;
  int instrument = 0;
  int num_steps = SEQ_PAR_NumStepsGet(track);
  int step, max, i;
  u8 is_trg, layer;
  char *word;

  if( ai_parse_layer(out, track, brkt, &is_trg, &layer) < 0 )
    return -1;
  if( is_trg )
    num_steps = SEQ_TRG_NumStepsGet(track);

  step = get_dec(strtok_r(NULL, " \t", brkt)) - 1;
  if( step < 0 || step >= num_steps ) {
    out("#end error step: expected 1..%d", num_steps);
    return -1;
  }

  max = is_trg ? 1 : SEQ_PAR_MaxValueGet(SEQ_PAR_AssignmentGet(track, layer));
  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    s32 value;
    if( word[0] == 'i' && num_values == 0 ) {
      instrument = get_dec(&word[1]) - 1;
      if( instrument < 0 || instrument >= SEQ_PAR_NumInstrumentsGet(track) ) {
	out("#end error instrument: expected i1..i%d", SEQ_PAR_NumInstrumentsGet(track));
	return -1;
      }
      continue;
    }
    value = get_dec(word);
    if( value < 0 || value > max ) {
      out("#end error value %d: '%s', expected 0..%d", num_values+1, word, max);
      return -1;
    }
    if( num_values >= (int)sizeof(values) || step + num_values >= num_steps ) {
      out("#end error too many values: the track has %d steps", num_steps);
      return -1;
    }
    values[num_values++] = value;
  }
  if( num_values == 0 ) {
    out("#end error no values");
    return -1;
  }

  for(i=0; i<num_values; ++i) {
    if( is_trg )
      SEQ_TRG_Set(track, step+i, layer, instrument, values[i]);
    else
      SEQ_PAR_Set(track, step+i, layer, instrument, values[i]);
  }

  out("#end ok");
  return 0;
}

// ai clear <track> [par|trg <layer>] [i<inst>]: initial values (triggers: 0)
static s32 ai_clear(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  int instrument = -1; // all
  int num_instruments = SEQ_PAR_NumInstrumentsGet(track);
  s32 only_trg = -1; // all layers
  u8 is_trg = 0, layer = 0;
  char *word;
  int i, l, s;

  // "par|trg <layer>" first, then "i<inst>"
  char *rest = *brkt;
  while( rest && (*rest == ' ' || *rest == '\t') )
    ++rest;
  if( rest && (strncmp(rest, "par", 3) == 0 || strncmp(rest, "trg", 3) == 0) ) {
    if( ai_parse_layer(out, track, brkt, &is_trg, &layer) < 0 )
      return -1;
    only_trg = is_trg;
  }
  if( (word = strtok_r(NULL, " \t", brkt)) ) {
    instrument = (word[0] == 'i') ? (get_dec(&word[1]) - 1) : -1;
    if( instrument < 0 || instrument >= num_instruments ) {
      out("#end error instrument: expected i1..i%d", num_instruments);
      return -1;
    }
  }

  for(i=0; i<num_instruments; ++i) {
    if( instrument >= 0 && i != instrument )
      continue;
    for(l=0; l<SEQ_PAR_NumLayersGet(track); ++l) {
      if( only_trg == 1 || (only_trg == 0 && l != layer) )
	continue;
      u8 value = SEQ_PAR_InitValueGet(SEQ_PAR_AssignmentGet(track, l), l);
      for(s=0; s<SEQ_PAR_NumStepsGet(track); ++s)
	SEQ_PAR_Set(track, s, l, i, value);
    }
    for(l=0; l<SEQ_TRG_NumLayersGet(track); ++l) {
      if( only_trg == 0 || (only_trg == 1 && l != layer) )
	continue;
      for(s=0; s<SEQ_TRG_NumStepsGet(track); ++s)
	SEQ_TRG_Set(track, s, l, i, 0);
    }
  }

  out("#end ok");
  return 0;
}

// ai cfg <track> <key>=<value> ...
// all keys are checked before anything is changed
#define AI_CFG_MAX 16
static s32 ai_cfg(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  seq_cc_trk_t *tcc = &seq_cc_trk[track];
  u8 drum_mode = tcc->event_mode == SEQ_EVENT_MODE_Drum;
  int num_steps = SEQ_PAR_NumStepsGet(track);
  u8 cc[AI_CFG_MAX];
  u8 cc_value[AI_CFG_MAX];
  u16 preset_layers = 0; // layers with a new type get the preset values
  int num = 0;
  int ticks = -1, triplets = -1;
  char *word;
  int i;

  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    char *value_str = strchr(word, '=');
    s32 value, id = -1, min = 0, max = 127;
    if( value_str == NULL ) {
      out("#end error expected <key>=<value>: '%s'", word);
      return -1;
    }
    *value_str++ = 0;
    value = get_dec(value_str);

    if( strcmp(word, "length") == 0 ) {
      id = SEQ_CC_LENGTH; min = 1; max = num_steps; value -= 1; min -= 1; max -= 1;
    } else if( strcmp(word, "loop") == 0 ) {
      id = SEQ_CC_LOOP; min = 1; max = num_steps; value -= 1; min -= 1; max -= 1;
    } else if( strcmp(word, "chn") == 0 ) {
      id = SEQ_CC_MIDI_CHANNEL; value -= 1; max = 15;
    } else if( strcmp(word, "dir") == 0 ) {
      id = SEQ_CC_DIRECTION; max = 6;
      value = ai_find_name(&ai_direction_names[0][0], sizeof(ai_direction_names[0]), 7, value_str);
    } else if( strcmp(word, "mode") == 0 ) {
      id = SEQ_CC_MODE; max = 3;
      value = ai_find_name(&ai_play_mode_names[0][0], sizeof(ai_play_mode_names[0]), 4, value_str);
    } else if( strcmp(word, "transpose") == 0 || strcmp(word, "octave") == 0 ) {
      id = (word[0] == 't') ? SEQ_CC_TRANSPOSE_SEMI : SEQ_CC_TRANSPOSE_OCT;
      char *end;
      value = strtol(value_str, &end, 10);
      if( end == value_str || *end || value < -8 || value > 7 ) {
	out("#end error %s: expected -8..7", word);
	return -1;
      }
      value &= 0xf; max = 15;
    } else if( strcmp(word, "step_ticks") == 0 ) {
      ticks = value;
      continue;
    } else if( strcmp(word, "triplets") == 0 ) {
      if( value < 0 || value > 1 ) {
	out("#end error triplets: expected 0 or 1");
	return -1;
      }
      triplets = value;
      continue;
    } else if( strncmp(word, "par_", 4) == 0 && word[5] == 0 ) {
      s32 layer = ai_get_layer(&word[4]);
      if( layer < 0 || layer >= SEQ_PAR_NumLayersGet(track) ) {
	out("#end error %s: the track has %d par layers", word, SEQ_PAR_NumLayersGet(track));
	return -1;
      }
      id = drum_mode ? (SEQ_CC_PAR_ASG_DRUM_LAYER_A + layer) : (SEQ_CC_LAY_CONST_A1 + layer);
      value = ai_find_name(&ai_par_type_names[0][0], sizeof(ai_par_type_names[0]), SEQ_PAR_NUM_TYPES, value_str);
      max = SEQ_PAR_NUM_TYPES - 1;
      preset_layers |= 1 << layer;
    } else if( strncmp(word, "cc_", 3) == 0 && word[4] == 0 && !drum_mode ) {
      s32 layer = ai_get_layer(&word[3]);
      if( layer < 0 || layer >= SEQ_PAR_NumLayersGet(track) ) {
	out("#end error %s: the track has %d par layers", word, SEQ_PAR_NumLayersGet(track));
	return -1;
      }
      id = SEQ_CC_LAY_CONST_B1 + layer;
      if( strcmp(value_str, "off") == 0 )
	value = max = 0x80;
    } else if( drum_mode && word[0] && strchr(word, '_') && strncmp(strchr(word, '_'), "_i", 2) == 0 ) {
      // note_i<n>, vel_i<n>, accent_i<n>
      s32 inst = get_dec(strchr(word, '_') + 2) - 1;
      int row = (strncmp(word, "note_", 5) == 0) ? 0 : (strncmp(word, "vel_", 4) == 0) ? 1 : (strncmp(word, "accent_", 7) == 0) ? 2 : -1;
      if( row < 0 || inst < 0 || inst >= SEQ_PAR_NumInstrumentsGet(track) ) {
	out("#end error %s: expected note_i<n>, vel_i<n> or accent_i<n>, n=1..%d", word, SEQ_PAR_NumInstrumentsGet(track));
	return -1;
      }
      id = SEQ_CC_LAY_CONST_A1 + 16*row + inst;
    } else {
      out("#end error unknown key '%s'", word);
      return -1;
    }

    if( value < min || value > max ) {
      out("#end error %s: invalid value '%s'", word, value_str);
      return -1;
    }
    if( num >= AI_CFG_MAX ) {
      out("#end error too many keys (max. %d)", AI_CFG_MAX);
      return -1;
    }
    cc[num] = id;
    cc_value[num++] = value;
  }

  if( ticks >= 0 || triplets >= 0 ) {
    seq_core_clkdiv_t clkdiv = tcc->clkdiv;
    if( triplets >= 0 )
      clkdiv.TRIPLETS = triplets;
    if( ticks >= 0 ) {
      int unit = clkdiv.TRIPLETS ? 4 : 6;
      if( (ticks % unit) != 0 || ticks < unit || ticks > 256*unit ) {
	out("#end error step_ticks: expected a multiple of %d, %d..%d", unit, unit, 256*unit);
	return -1;
      }
      clkdiv.value = ticks / unit - 1;
    }
    if( num + 2 > AI_CFG_MAX ) {
      out("#end error too many keys (max. %d)", AI_CFG_MAX);
      return -1;
    }
    cc[num] = SEQ_CC_CLK_DIVIDER;
    cc_value[num++] = clkdiv.value;
    cc[num] = SEQ_CC_CLKDIV_FLAGS;
    cc_value[num++] = clkdiv.flags;
  }

  for(i=0; i<num; ++i)
    SEQ_CC_Set(track, cc[i], cc_value[i]);
  for(i=0; i<16; ++i)
    if( preset_layers & (1 << i) )
      SEQ_LAYER_CopyParLayerPreset(track, i);

  out("#end ok");
  return 0;
}

static s32 TERMINAL_ParseAI(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *cmd = strtok_r(NULL, separators, brkt);
  char *arg;
  s32 track;

  if( cmd == NULL || strcmp(cmd, "help") == 0 ) {
    out("ai v%d: commands for AI assistants and scripts", AI_PROTOCOL_VERSION);
    out("  ai info [<track>]: transport, patterns, track settings and layers");
    out("  ai get <track> [par|trg <A..P>] [<from>-<to>] [i<inst>]: step values");
    out("  ai begin <track>: save the track for ai undo (undo=0: not available)");
    out("  ai undo: restore the track saved by ai begin");
    out("  ai set <track> par|trg <A..P> <step> [i<inst>] <value> ...: write steps");
    out("  ai clear <track> [par|trg <A..P>] [i<inst>]: initial values, triggers off");
    out("  ai cfg <track> <key>=<value> ...: length loop dir mode chn transpose octave");
    out("    step_ticks triplets par_<A..P>=<type> cc_<A..P>=<cc|off> note|vel|accent_i<n>");
    out("#end ok");
    return 0;
  }

  if( strcmp(cmd, "info") == 0 ) {
    arg = strtok_r(NULL, separators, brkt);
    track = arg ? ai_get_track(arg) : SEQ_UI_VisibleTrackGet();
    if( track < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    return ai_info(out, track);
  }

  if( strcmp(cmd, "get") == 0 ) {
    if( (track = ai_get_track(strtok_r(NULL, separators, brkt))) < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    return ai_get(out, track, brkt);
  }

  if( strcmp(cmd, "undo") == 0 ) {
#if AI_UNDO
    s32 undo_track = SEQ_UI_UTIL_UndoTrack();
    if( undo_track >= 0 ) {
      out("track=%d", undo_track+1);
      out("#end ok");
      return 0;
    }
#endif
    out("#end error nothing to undo (ai begin; not available on LPC17 and V4 Lite)");
    return -1;
  }

  if( strcmp(cmd, "begin") == 0 || strcmp(cmd, "set") == 0 || strcmp(cmd, "clear") == 0 || strcmp(cmd, "cfg") == 0 ) {
    if( (track = ai_get_track(strtok_r(NULL, separators, brkt))) < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    if( cmd[0] == 's' )
      return ai_set(out, track, brkt);
    if( cmd[0] == 'c' && cmd[1] == 'l' )
      return ai_clear(out, track, brkt);
    if( cmd[0] == 'c' )
      return ai_cfg(out, track, brkt);
#if AI_UNDO
    out("undo=%d", (SEQ_UI_UTIL_UndoUpdate(track) >= 0) ? 1 : 0);
#else
    out("undo=0");
#endif
    out("#end ok");
    return 0;
  }

  out("#end error unknown command: ai %s", cmd);
  return -1;
}


s32 SEQ_TERMINAL_PrintHelp(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("Welcome to " MIOS32_LCD_BOOT_MSG_LINE1 "!");
  out("Following commands are available:");
  out("  system:         print system info");
  out("  memory:         print memory allocation info");
  out("  sdcard:         print SD Card info");
  out("  sdcard_format:  formats the SD Card (you will be asked for confirmation)");
  out("  global:         print global configuration");
  out("  config:         print local session configuration");
  out("  tracks:         print overview of all tracks");
  out("  track <track>:  print info about a specific track");
  out("  ai [help]:      commands for AI assistants and scripts (machine-readable)");
  out("  mixer:          print current mixer map");
  out("  song:           print current song info");
  out("  grooves:        print groove templates");
  out("  bookmarks:      print bookmarks");
  out("  router:         print MIDI router info");
  out("  tpd <string>:   print a scrolled text on the TPD");
#ifndef MBSEQV4L
  out("  lcd <string>:   print a message on LCD");
#endif
  out("  set router <node> <in-port> <off|channel|all> <out-port> <off|channel|all>: change router setting");
  out("  set mclk_in  <in-port>  <on|off>: change MIDI IN Clock setting");
  out("  set mclk_out <out-port> <on|off>: change MIDI OUT Clock setting");
  out("  set din_testmode <on|off>: change DIN (button/encoder) testmode (current: %s)", app_din_testmode ? "on" : "off");
  out("  set blm_port <off|in-port>: change BLM input port (same port is used for output)");
  out("  set rec_quantisation <1..100>: change record quantisation (default: 10%%, current: %d%%)\n", seq_record_quantize);
  out("  set seq_pattern_log_load_time <on|off>: log pattern load time (current: %s)", seq_pattern_log_load_time ? "on" : "off");

  MUTEX_MIDIOUT_TAKE;
#if !defined(MIOS32_FAMILY_EMULATION)
#if !defined(MIOS32_DONT_USE_AOUT)
  AOUT_TerminalHelp(_output_function);
#endif
#endif
#ifdef MIOS32_LCD_universal
  APP_LCD_TerminalHelp(_output_function);
#endif
#if !defined(MIOS32_DONT_USE_OSC)
#if !defined(MIOS32_FAMILY_EMULATION)
  UIP_TERMINAL_Help(_output_function);
#endif
#endif
  MUTEX_MIDIOUT_GIVE;

  out("  play or start:  emulates the PLAY button");
  out("  stop:           emulates the STOP button");
  out("  store or save:  stores session under the current name on SD Card");
  out("  restore:        restores complete session from SD Card");
  out("  saveas <name>:  saves the current session under a new name");
  out("  new <name>:     creates a new session");
  out("  delete <name>:  deletes a session");
  out("  backup:         creates a .tar file of the entire SD card");
  out("  session:        prints the current session name");
  out("  sessions:       prints all available sessions");
  out("  dbg_record:     prints active notes which are recorded");
#ifndef MBSEQV4L
  out("  screen_saver:   enables the screen saver immediately");
#endif
  out("  reset:          resets the MIDIbox SEQ (!)");
  out("  help:           this page");

  return 0; // no error
}

// Help function
static void stringNote(char *label, u8 note)
{
  const char noteTab[12][3] = { "C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-" };

  // print "---" if note number is 0
  if( note == 0 )
    sprintf(label, "---  ");
  else {
    u8 octave = note / 12;
    note %= 12;

    // print semitone and octave (-2): up to 4 chars
    sprintf(label, "%s%d  ",
	    noteTab[note],
	    (int)octave-2);
  }
}



s32 SEQ_TERMINAL_PrintSystem(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;
  char str_buffer[128];

  out("System Informations:");
  out("====================");
  out(MIOS32_LCD_BOOT_MSG_LINE1 " " MIOS32_LCD_BOOT_MSG_LINE2 "");

  mios32_sys_time_t t = MIOS32_SYS_TimeGet();
  int hours = (t.seconds / 3600) % 24;
  int minutes = (t.seconds % 3600) / 60;
  int seconds = (t.seconds % 3600) % 60;

  out("Operating System: MIOS32");
  out("Board: " MIOS32_BOARD_STR "");
  out("Chip Family: " MIOS32_FAMILY_STR "");
  if( MIOS32_SYS_SerialNumberGet((char *)str_buffer) >= 0 )
    out("Serial Number: %s\n", str_buffer);
  else
    out("Serial Number: ?");
  out("Flash Memory Size: %d bytes\n", MIOS32_SYS_FlashSizeGet());
  out("RAM Size: %d bytes\n", MIOS32_SYS_RAMSizeGet());

  {
    out("MIDI IN Ports:");
    int num = SEQ_MIDI_PORT_InNumGet();
    int i;
    for(i=0; i<num; ++i) {
      mios32_midi_port_t port = SEQ_MIDI_PORT_InPortGet(i);
      out("  - %s (%s)\n", SEQ_MIDI_PORT_InNameGet(i), SEQ_MIDI_PORT_InCheckAvailable(port) ? "available" : "not available");
    }    
  }

  {
    out("MIDI OUT Ports:");
    int num = SEQ_MIDI_PORT_OutNumGet();
    int i;
    for(i=0; i<num; ++i) {
      mios32_midi_port_t port = SEQ_MIDI_PORT_OutPortGet(i);
      out("  - %s (%s)\n", SEQ_MIDI_PORT_OutNameGet(i), SEQ_MIDI_PORT_OutCheckAvailable(port) ? "available" : "not available");
    }    
  }

  out("Systime: %02d:%02d:%02d\n", hours, minutes, seconds);
  out("CPU Load: %d%%\n", SEQ_STATISTICS_CurrentCPULoad());
  out("MIDI Scheduler: Alloc %3d/%3d Drops: %3d",
	    seq_midi_out_allocated, seq_midi_out_max_allocated, seq_midi_out_dropouts);

  u32 stopwatch_value_max = SEQ_STATISTICS_StopwatchGetValueMax();
  u32 stopwatch_value = SEQ_STATISTICS_StopwatchGetValue();
  if( stopwatch_value_max == 0xffffffff ) {
    out("Stopwatch: Overrun!");
  } else if( !stopwatch_value_max ) {
    out("Stopwatch: no result yet");
  } else {
    out("Stopwatch: %d/%d uS\n", stopwatch_value, stopwatch_value_max);
  }

  u8 scale, root_selection, root;
  SEQ_CORE_FTS_GetScaleAndRoot(0, 0, 0, NULL, &scale, &root_selection, &root);
  char root_note_str[20];
  stringNote(root_note_str, root + 0x3c);
  out("Current Root Note (via %s): %s\n",
      root_selection == 0 ? "Keyboard" : "Selection",
      root_note_str);

#if !defined(MIOS32_FAMILY_EMULATION) && (configGENERATE_RUN_TIME_STATS || configUSE_TRACE_FACILITY)
  // send Run Time Stats to MIOS terminal
  out("FreeRTOS Task RunTime Stats:");
  FREERTOS_UTILS_RunTimeStats();
#endif

  out("done.");

  return 0; // no error
}


s32 SEQ_TERMINAL_PrintGlobalConfig(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("Global Configuration:");
  out("=====================");
  SEQ_FILE_GC_Debug();

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintBookmarks(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("Global Bookmarks:");
  out("=================");
  SEQ_FILE_BM_Debug(1);

  out("");

  out("Session Bookmarks:");
  out("==================");
  SEQ_FILE_BM_Debug(0);

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintSessionConfig(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("Session Configuration:");
  out("======================");
  SEQ_FILE_C_Debug();

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintTracks(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;
  char str_buffer[128];

  out("Track Overview:");
  out("===============");

  out("| Track | Mode  | Layer P/T/I | Steps P/T | Length | Port  | Chn. | Muted |");
  out("+-------+-------+-------------+-----------+--------+-------+------+-------+");

  u8 track;
  for(track=0; track<SEQ_CORE_NUM_TRACKS; ++track) {
    seq_event_mode_t event_mode = SEQ_CC_Get(track, SEQ_CC_MIDI_EVENT_MODE);
    u16 num_instruments = SEQ_TRG_NumInstrumentsGet(track);
    u16 num_par_layers = SEQ_PAR_NumLayersGet(track);
    u16 num_par_steps = SEQ_PAR_NumStepsGet(track);
    u16 num_trg_layers = SEQ_TRG_NumLayersGet(track);
    u16 num_trg_steps = SEQ_TRG_NumStepsGet(track);
    u16 length = (u16)SEQ_CC_Get(track, SEQ_CC_LENGTH) + 1;
    mios32_midi_port_t midi_port = SEQ_CC_Get(track, SEQ_CC_MIDI_PORT);
    u8 midi_chn = SEQ_CC_Get(track, SEQ_CC_MIDI_CHANNEL) + 1;

    sprintf(str_buffer, "| G%dT%d  | %s |",
	    (track/4)+1, (track%4)+1,
	    SEQ_LAYER_GetEvntModeName(event_mode));

    sprintf((char *)(str_buffer + strlen(str_buffer)), "   %2d/%2d/%2d  |  %3d/%3d  |   %3d  | %s%c |  %2d  |",
	    num_par_layers, num_trg_layers, num_instruments, 
	    num_par_steps, num_trg_steps,
	    length,
	    SEQ_MIDI_PORT_OutNameGet(SEQ_MIDI_PORT_OutIxGet(midi_port)),
	    SEQ_MIDI_PORT_OutCheckAvailable(midi_port) ? ' ' : '*',
	    midi_chn);

    if( seq_core_trk_muted & (1 << track) )
      sprintf((char *)(str_buffer + strlen(str_buffer)), "  yes  |");
    else if( seq_core_trk[track].layer_muted )
      sprintf((char *)(str_buffer + strlen(str_buffer)), " layer |");
    else
      sprintf((char *)(str_buffer + strlen(str_buffer)), "  no   |");

    out(str_buffer);
  }

  out("+-------+-------+-------------+-----------+--------+-------+------+-------+");

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintTrack(void *_output_function, u8 track)
{
  void (*out)(char *format, ...) = _output_function;

  out("Track Parameters of G%dT%d", (track/4)+1, (track%4)+1);
  out("========================");

  SEQ_FILE_T_Debug(track);

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintCurrentMixerMap(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  char str_buffer[128];
  u8 map = SEQ_MIXER_NumGet();
  int i;

  out("Mixer Map #%3d\n", map+1);
  out("==============");

  out("|Num|Port|Chn|Prg|Vol|Pan|Rev|Cho|Mod|CC1|CC2|CC3|CC4|C1A|C2A|C3A|C4A|");
  out("+---+----+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+");

  for(i=0; i<16; ++i) {
    sprintf(str_buffer, "|%3d|%s|", i, SEQ_MIDI_PORT_OutNameGet(SEQ_MIDI_PORT_OutIxGet(SEQ_MIXER_Get(i, SEQ_MIXER_PAR_PORT))));

    int par;

    for(par=1; par<2; ++par)
      sprintf((char *)(str_buffer + strlen(str_buffer)), "%3d|", SEQ_MIXER_Get(i, par)+1);

    for(par=2; par<12; ++par) {
      u8 value = SEQ_MIXER_Get(i, par);
      if( value )
	sprintf((char *)(str_buffer + strlen(str_buffer)), "%3d|", value-1);
      else
	sprintf((char *)(str_buffer + strlen(str_buffer)), " - |");
    }

    for(par=12; par<16; ++par)
      sprintf((char *)(str_buffer + strlen(str_buffer)), "%3d|", SEQ_MIXER_Get(i, par));

    out("%s\n", str_buffer);
  }

  out("+---+----+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+");
  out("done.");

  return 0; // no error
}


s32 SEQ_TERMINAL_PrintCurrentSong(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  u8 song = SEQ_SONG_NumGet();

  out("Song #%2d\n", song+1);
  out("========");

  out("Name: '%s'\n", seq_song_name);
  MIOS32_MIDI_SendDebugHexDump((u8 *)&seq_song_steps[0], SEQ_SONG_NUM_STEPS*sizeof(seq_song_step_t));

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintGrooveTemplates(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("Groove Templates:");
  out("=================");
  SEQ_FILE_G_Debug();

  out("done.");

  return 0; // no error
}

s32 SEQ_TERMINAL_PrintMemoryInfo(void *_output_function)
{
#if defined(MIOS32_FAMILY_EMULATION)
  void (*out)(char *format, ...) = _output_function;
  out("Not supported in emulation!");
#else
  MUTEX_MIDIOUT_TAKE;
  vPortMallocDebugInfo();
  MUTEX_MIDIOUT_GIVE;
#endif

  return 0; // no error
}


///////////////////////////////////////////////////////////////////
// These time and date functions and other bits of following code were adapted from 
// Rickey's world of Microelectronics under the creative commons 2.5 license.
// http://www.8051projects.net/mmc-sd-interface-fat16/final-code.php
static void ShowFatTime(u32 ThisTime, char* msg)
{
   u8 AM = 1;

   int Hour, Minute, Second;

   Hour = ThisTime >> 11;        // bits 15 through 11 hold Hour...
   Minute = ThisTime & 0x07E0;   // bits 10 through 5 hold Minute... 0000 0111 1110 0000
   Minute = Minute >> 5;
   Second = ThisTime & 0x001F;   //bits 4 through 0 hold Second...   0000 0000 0001 1111
   
   if( Hour > 11 )
   {
      AM = 0;
      if( Hour > 12 )
         Hour -= 12;
   }
     
   sprintf( msg, "%02d:%02d:%02d %s", Hour, Minute, Second*2,
         (AM)?"AM":"PM");
   return;
}

static void ShowFatDate(u32 ThisDate, char* msg)
{

   int Year, Month, Day;

   Year = ThisDate >> 9;         // bits 15 through 9 hold year...
   Month = ThisDate & 0x01E0;    // bits 8 through 5 hold month... 0000 0001 1110 0000
   Month = Month >> 5;
   Day = ThisDate & 0x001F;      //bits 4 through 0 hold day...    0000 0000 0001 1111
   sprintf( msg, "%02d/%02d/%02d", Month, Day, Year-20);
   return;
}


s32 SEQ_TERMINAL_PrintSdCardInfo(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  FRESULT res;
  FILINFO fno;
  DIR dir;
  char *fn;
  char str_buffer[128];

  out("SD Card Informations");
  out("====================");

#if !defined(MIOS32_FAMILY_EMULATION)
  // this yield ensures, that Debug Messages are sent before we continue the execution
  // Since MIOS Studio displays the time at which the messages arrived, this allows
  // us to measure the delay of following operations
  taskYIELD();

  MUTEX_SDCARD_TAKE;
  FILE_PrintSDCardInfos();
  MUTEX_SDCARD_GIVE;
#endif

  out("");
  out("Reading Root Directory");
  out("======================");

  taskYIELD();

  if( !FILE_SDCardAvailable() ) {
    sprintf(str_buffer, "not connected");
  } else if( !FILE_VolumeAvailable() ) {
    sprintf(str_buffer, "Invalid FAT");
  } else {
    out("Retrieving SD Card informations - please wait!");
    MUTEX_SDCARD_TAKE;
    FILE_UpdateFreeBytes();
    MUTEX_SDCARD_GIVE;

    sprintf(str_buffer, "'%s': %u of %u MB free", 
	    FILE_VolumeLabel(),
	    (unsigned int)(FILE_VolumeBytesFree()/1000000),
	    (unsigned int)(FILE_VolumeBytesTotal()/1000000));
  }
  out("SD Card: %s\n", str_buffer);

  taskYIELD();

#if _USE_LFN
  static char lfn[_MAX_LFN * (_DF1S ? 2 : 1) + 1];
  fno.lfname = lfn;
  fno.lfsize = sizeof(lfn);
#endif

  MUTEX_SDCARD_TAKE;
  if( (res=f_opendir(&dir, "/")) != FR_OK ) {
    out("Failed to open root directory - error status: %d\n", res);
  } else {
    while( (f_readdir(&dir, &fno) == FR_OK) && fno.fname[0] ) {
#if _USE_LFN
      fn = *fno.lfname ? fno.lfname : fno.fname;
#else
      fn = fno.fname;
#endif
      char date[10];
      ShowFatDate(fno.fdate,(char*)&date);
      char time[12];
      ShowFatTime(fno.ftime,(char*)&time);
      out("[%s%s%s%s%s%s%s] %s  %s   %s %u %s\n",
		(fno.fattrib & AM_RDO ) ? "r" : ".",
		(fno.fattrib & AM_HID ) ? "h" : ".",
		(fno.fattrib & AM_SYS ) ? "s" : ".",
		(fno.fattrib & AM_VOL ) ? "v" : ".",
		(fno.fattrib & AM_LFN ) ? "l" : ".",
		(fno.fattrib & AM_DIR ) ? "d" : ".",
		(fno.fattrib & AM_ARC ) ? "a" : ".",
		date,time,
		(fno.fattrib & AM_DIR) ? "<DIR>" : " ",
		fno.fsize,fn);
    }
  }
  MUTEX_SDCARD_GIVE;

  taskYIELD();

  out("");
  out("Checking SD Card at application layer");
  out("=====================================");

  out("Current session: /SESSIONS/%s\n", seq_file_session_name);

  {
    u8 bank;
    for(bank=0; bank<SEQ_FILE_B_NUM_BANKS; ++bank) {
      int num_patterns = SEQ_FILE_B_NumPatterns(bank);
      if( num_patterns )
	out("File /SESSIONS/%s/MBSEQ_B%d.V4: valid (%d patterns)\n", seq_file_session_name, bank+1, num_patterns);
      else
	out("File /SESSIONS/%s/MBSEQ_B%d.V4: doesn't exist\n", seq_file_session_name, bank+1, num_patterns);
    }

    int num_maps = SEQ_FILE_M_NumMaps();
    if( num_maps )
      out("File /SESSIONS/%s/MBSEQ_M.V4: valid (%d mixer maps)\n", seq_file_session_name, num_maps);
    else
      out("File /SESSIONS/%s/MBSEQ_M.V4: doesn't exist\n", seq_file_session_name);
    
    int num_songs = SEQ_FILE_S_NumSongs();
    if( num_songs )
      out("File /SESSIONS/%s/MBSEQ_S.V4: valid (%d songs)\n", seq_file_session_name, num_songs);
    else
      out("File /SESSIONS/%s/MBSEQ_S.V4: doesn't exist\n", seq_file_session_name);

    if( SEQ_FILE_G_Valid() )
      out("File /SESSIONS/%s/MBSEQ_G.V4: valid\n", seq_file_session_name);
    else
      out("File /SESSIONS/%s/MBSEQ_G.V4: doesn't exist\n", seq_file_session_name);
    
    if( SEQ_FILE_BM_Valid(0) )
      out("File /SESSIONS/%s/MBSEQ_BM.V4: valid\n", seq_file_session_name);
    else
      out("File /SESSIONS/%s/MBSEQ_BM.V4: doesn't exist\n", seq_file_session_name);
    
    if( SEQ_FILE_C_Valid() )
      out("File /SESSIONS/%s/MBSEQ_C.V4: valid\n", seq_file_session_name);
    else
      out("File /SESSIONS/%s/MBSEQ_C.V4: doesn't exist\n", seq_file_session_name);

    if( SEQ_FILE_GC_Valid() )
      out("File /MBSEQ_C.V4: valid");
    else
      out("File /MBSEQ_C.V4: doesn't exist");

    if( SEQ_FILE_BM_Valid(1) )
      out("File /MBSEQ_BM.V4: valid");
    else
      out("File /MBSEQ_BM.V4: doesn't exist");

#ifndef MBSEQV4L    
    if( SEQ_FILE_HW_Valid() )
      out("File /MBSEQ_HW.V4: valid");
    else
      out("File /MBSEQ_HW.V4: doesn't exist or hasn't been re-loaded");
#else
    if( SEQ_FILE_HW_Valid() )
      out("File /MBSEQ_HW.V4L: valid");
    else
      out("File /MBSEQ_HW.V4L: doesn't exist or hasn't been re-loaded");
#endif
  }

  out("done.");

  return 0; // no error
}


s32 SEQ_TERMINAL_PrintRouterInfo(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("MIDI Router Nodes (change with 'set router <node> <in-port> <channel> <out-port> <channel>)");
  out("Example: set router 1 IN1 all USB1 all");

  u8 node;
  seq_midi_router_node_t *n = &seq_midi_router_node[0];
  for(node=0; node<SEQ_MIDI_ROUTER_NUM_NODES; ++node, ++n) {

    char src_chn[10];
    if( !n->src_chn )
      sprintf(src_chn, "off");
    else if( n->src_chn > 16 )
      sprintf(src_chn, "all");
    else
      sprintf(src_chn, "#%2d", n->src_chn);

    char dst_chn[10];
    if( !n->dst_chn )
      sprintf(dst_chn, "off");
    else if( n->dst_chn == 17 )
      sprintf(dst_chn, "All");
    else if( n->dst_chn == 18 )
      sprintf(dst_chn, "Trk");
    else if( n->dst_chn >= 19 )
      sprintf(dst_chn, "STk");
    else
      sprintf(dst_chn, "#%2d", n->dst_chn);

    out("  %2d  SRC:%s %s  DST:%s %s",
	node+1,
	SEQ_MIDI_PORT_InNameGet(SEQ_MIDI_PORT_InIxGet(n->src_port)),
	src_chn,
	SEQ_MIDI_PORT_OutNameGet(SEQ_MIDI_PORT_OutIxGet(n->dst_port)),
	dst_chn);
  }

  out("");
  out("MIDI Clock (change with 'set mclk_in <in-port> <on|off>' resp. 'set mclk_out <out-port> <on|off>')");

  int num_mclk_ports = SEQ_MIDI_PORT_ClkNumGet();
  int port_ix;
  for(port_ix=0; port_ix<num_mclk_ports; ++port_ix) {
    mios32_midi_port_t mclk_port = SEQ_MIDI_PORT_ClkPortGet(port_ix);

    s32 enab_rx = SEQ_MIDI_ROUTER_MIDIClockInGet(mclk_port);
    if( !SEQ_MIDI_PORT_ClkCheckAvailable(mclk_port) )
      enab_rx = -1; // MIDI In port not available

    s32 enab_tx = SEQ_MIDI_ROUTER_MIDIClockOutGet(mclk_port);
    if( !SEQ_MIDI_PORT_ClkCheckAvailable(mclk_port) )
      enab_tx = -1; // MIDI In port not available

    out("  %s  IN:%s  OUT:%s\n",
	SEQ_MIDI_PORT_ClkNameGet(port_ix),
	(enab_rx == 0) ? "off" : ((enab_rx == 1) ? "on " : "---"),
	(enab_tx == 0) ? "off" : ((enab_tx == 1) ? "on " : "---"));
  }

  return 0; // no error
}
