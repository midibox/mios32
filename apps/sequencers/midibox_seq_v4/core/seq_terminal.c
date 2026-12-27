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
#include "seq_scale.h"
#include "seq_groove.h"
#include "seq_chord.h"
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
  if( UIP_TERMINAL_ParseLine(input, _output_function) >= 1 ) {
    MUTEX_MIDIOUT_GIVE;
    return 0; // command parsed by UIP Terminal
  }
#endif
#endif

#if !defined(MIOS32_FAMILY_EMULATION)
#if !defined(MIOS32_DONT_USE_AOUT)
  if( AOUT_TerminalParseLine(input, _output_function) >= 1 ) {
    MUTEX_MIDIOUT_GIVE;
    return 0; // command parsed
  }
#endif
#endif

#ifdef MIOS32_LCD_universal
  if( APP_LCD_TerminalParseLine(input, _output_function) >= 1 ) {
    MUTEX_MIDIOUT_GIVE;
    return 0; // command parsed
  }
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

static void ai_info_cfg(void *_output_function, u8 track);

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
  ai_info_cfg(out, track);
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

// a decimal integer with optional sign, the whole string; returns 0 or -1
static s32 ai_parse_int(const char *str, s32 *value)
{
  char *end;
  if( str == NULL || !*str )
    return -1;
  *value = strtol(str, &end, 10);
  return *end ? -1 : 0;
}

static const char ai_root_names[13][5] = {
  "keyb", "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"
};

// Nth1/Nth2 modes as on the LCD (mode 1..6, see SEQ_PAR_TYPE_NTH_*)
static const char ai_nth_names[7][3] = { "-", "Mu", "Pl", "Ac", "Ro", "Fx", "Nx" };

// layer types whose values are shown and entered in a notation instead of numbers
static u8 ai_par_is_symbolic(seq_par_layer_type_t type)
{
  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2:
  case SEQ_PAR_Type_Roll:
  case SEQ_PAR_Type_Roll2:
  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2:
  case SEQ_PAR_Type_Probability:
  case SEQ_PAR_Type_Root:
  case SEQ_PAR_Type_Scale:
    return 1;
  default:
    return 0;
  }
}

// the highest value of a layer type (chord3: number of chords)
static int ai_par_max(seq_par_layer_type_t type)
{
  if( type == SEQ_PAR_Type_Chord3 )
    return SEQ_CHORD_NumGet(2) - 1;
  return SEQ_PAR_MaxValueGet(type);
}

// the value of a step in the notation of its layer type (max. 5 characters)
static char *ai_par_format(char *dst, seq_par_layer_type_t type, u8 value)
{
  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2: // chord A..P (0..15), a..p (16..31) / octave 0..3, as on the LCD
    if( !value )
      strcpy(dst, "-");
    else
      sprintf(dst, "%c/%d", ((value & 0x10) ? 'a' : 'A') + (value & 0x0f), value >> 5);
    return dst;

  case SEQ_PAR_Type_Roll: // <triggers 2..5><U|D><attenuation 0..15>
    if( !value )
      strcpy(dst, "-");
    else
      sprintf(dst, "%d%c%02d", ((value & 0x30) >> 4) + 2, (value & 0x40) ? 'U' : 'D', value & 0x0f);
    return dst;

  case SEQ_PAR_Type_Roll2: // <triggers 2..5>x<distance in ticks>
    if( !value )
      strcpy(dst, "-");
    else
      sprintf(dst, "%dx%d", (value >> 5) + 2, (4 - (value >> 5)) * ((value & 0x1f) + 1));
    return dst;

  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2: { // <mode><bars 1..16>
    int mode = (value >> 4) & 0x7;
    if( mode == 0 )
      strcpy(dst, "-");
    else if( mode >= 7 )
      sprintf(dst, "%d", value);
    else
      sprintf(dst, "%s%d", ai_nth_names[mode], (value & 0x0f) + 1);
    return dst;
  }

  case SEQ_PAR_Type_Probability: // stored reversed
    sprintf(dst, "%d%%", (value >= 100) ? 0 : (100 - value));
    return dst;

  case SEQ_PAR_Type_Root: // glb, C..B
    strcpy(dst, (value % 13) ? ai_root_names[value % 13] : "glb");
    return dst;

  case SEQ_PAR_Type_Scale: // glb, s<scale>
    if( !value )
      strcpy(dst, "glb");
    else
      sprintf(dst, "s%d", value - 1);
    return dst;

  default:
    sprintf(dst, "%d", value);
    return dst;
  }
}

// a value in the notation of the layer type, or a number (raw value);
// returns the raw value or -1 if invalid
static s32 ai_par_parse_notation(seq_par_layer_type_t type, const char *word);
static s32 ai_par_parse(seq_par_layer_type_t type, const char *word)
{
  int max = ai_par_max(type);
  s32 value;

  if( ai_parse_int(word, &value) == 0 )
    return (value >= 0 && value <= max) ? value : -1;

  if( strcmp(word, "-") == 0 && type != SEQ_PAR_Type_Probability && ai_par_is_symbolic(type) )
    return 0;

  // the raw value 0 means "off": a notation that results in 0 (e.g. A/0, 2D00, 2x4) isn't possible
  value = ai_par_parse_notation(type, word);
  if( value == 0 && type != SEQ_PAR_Type_Probability && type != SEQ_PAR_Type_Root && type != SEQ_PAR_Type_Scale )
    return -1;
  return value;
}

static s32 ai_par_parse_notation(seq_par_layer_type_t type, const char *word)
{
  int max = ai_par_max(type);
  s32 value;
  int a, b;

  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2:
    if( word[1] != '/' || word[2] < '0' || word[2] > '3' || word[3] )
      return -1;
    if( word[0] >= 'A' && word[0] <= 'P' )
      return (word[0] - 'A') | ((word[2] - '0') << 5);
    if( word[0] >= 'a' && word[0] <= 'p' )
      return (word[0] - 'a' + 16) | ((word[2] - '0') << 5);
    return -1;

  case SEQ_PAR_Type_Roll:
    if( word[0] < '2' || word[0] > '5' || (word[1] != 'U' && word[1] != 'D') ||
	ai_parse_int(&word[2], &value) < 0 || word[2] == '-' || value < 0 || value > 15 )
      return -1;
    return ((word[0] - '2') << 4) | ((word[1] == 'U') ? 0x40 : 0) | value;

  case SEQ_PAR_Type_Roll2:
    if( word[0] < '2' || word[0] > '5' || word[1] != 'x' ||
	ai_parse_int(&word[2], &value) < 0 || word[2] == '-' )
      return -1;
    a = word[0] - '2';  // 0..3
    b = 4 - a;          // the distance is a multiple of b ticks
    if( value < b || (value % b) != 0 || value / b > 32 )
      return -1;
    return (a << 5) | (value / b - 1);

  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2:
    for(a=1; a<7; ++a)
      if( strncmp(word, ai_nth_names[a], 2) == 0 )
	break;
    if( a >= 7 || ai_parse_int(&word[2], &value) < 0 || word[2] == '-' || value < 1 || value > 16 )
      return -1;
    return (a << 4) | (value - 1);

  case SEQ_PAR_Type_Probability: {
    char buffer[8];
    int len = strlen(word);
    if( len < 2 || len > 4 || word[len-1] != '%' )
      return -1;
    memcpy(buffer, word, len-1);
    buffer[len-1] = 0;
    if( ai_parse_int(buffer, &value) < 0 || buffer[0] == '-' || value < 0 || value > 100 )
      return -1;
    return 100 - value;
  }

  case SEQ_PAR_Type_Root:
    if( strcmp(word, "glb") == 0 )
      return 0;
    for(a=1; a<13; ++a)
      if( strcmp(word, ai_root_names[a]) == 0 )
	return a;
    return -1;

  case SEQ_PAR_Type_Scale:
    if( strcmp(word, "glb") == 0 )
      return 0;
    if( word[0] != 's' || ai_parse_int(&word[1], &value) < 0 || word[1] == '-' ||
	value < 0 || value >= SEQ_SCALE_NumGet() || value >= max )
      return -1;
    return value + 1;

  default:
    return -1;
  }
}

// the accepted notation of a layer type for error messages
static const char *ai_par_hint(seq_par_layer_type_t type)
{
  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2:      return "- or <A..P|a..p>/<0..3> (ai list chords1|chords2)";
  case SEQ_PAR_Type_Roll:        return "- or <2..5><U|D><0..15>, e.g. 3D10";
  case SEQ_PAR_Type_Roll2:       return "- or <2..5>x<ticks>, e.g. 4x24";
  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2:        return "- or <Mu|Pl|Ac|Ro|Fx|Nx><1..16>, e.g. Pl4";
  case SEQ_PAR_Type_Probability: return "<0..100>%";
  case SEQ_PAR_Type_Root:        return "glb or C, C#, ... B";
  case SEQ_PAR_Type_Scale:       return "glb or s<n> (ai list scales)";
  default:                       return "0..max";
  }
}

// prints the steps first..last (0..) of a layer, 16 per line (8 for layer types with a notation)
static void ai_get_layer_steps(void *_output_function, u8 track, u8 is_trg, u8 layer, u8 instrument, int first, int last)
{
  void (*out)(char *format, ...) = _output_function;
  char line[100];
  char types[40];
  char value[8];
  seq_par_layer_type_t type = SEQ_PAR_Type_None;
  int per_line = 16;
  int step;

  if( is_trg ) {
    ai_trg_layer_types(track, layer, types, sizeof(types));
  } else {
    type = SEQ_PAR_AssignmentGet(track, layer);
    strcpy(types, (type < SEQ_PAR_NUM_TYPES) ? ai_par_type_names[type] : "none");
    if( ai_par_is_symbolic(type) )
      per_line = 8;
  }

  for(step=first; step<=last; step+=per_line) {
    int end = (step + per_line - 1 < last) ? (step + per_line - 1) : last;
    int len = sprintf(line, "%s %c i%d %s %d-%d:", is_trg ? "trg" : "par", 'A'+layer, instrument+1,
		      types, step+1, end+1);
    int s;
    for(s=step; s<=end; ++s) {
      if( is_trg )
	len += sprintf(&line[len], " %d", SEQ_TRG_Get(track, s, layer, instrument) ? 1 : 0);
      else
	len += sprintf(&line[len], " %s", ai_par_format(value, type, SEQ_PAR_Get(track, s, layer, instrument)));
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
  seq_par_layer_type_t type;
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

  type = is_trg ? SEQ_PAR_Type_None : SEQ_PAR_AssignmentGet(track, layer);
  max = is_trg ? 1 : ai_par_max(type);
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
    if( is_trg ) {
      if( ai_parse_int(word, &value) < 0 || value < 0 || value > 1 ) {
	out("#end error value %d: '%s', expected 0 or 1", num_values+1, word);
	return -1;
      }
    } else if( (value = ai_par_parse(type, word)) < 0 ) {
      if( type == SEQ_PAR_Type_Chord3 )
	out("#end error value %d: '%s', expected 0..%d (ai list chords3)", num_values+1, word, max);
      else if( ai_par_is_symbolic(type) )
	out("#end error value %d: '%s', expected %s", num_values+1, word, ai_par_hint(type));
      else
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


// the name of an echo delay (internal value 0..22) in lower case, e.g. "16t", "rnd1"
static char *ai_echo_delay_name(char *dst, u8 value)
{
  const char *src = SEQ_CORE_Echo_GetDelayModeName(value);
  char *p = dst;
  int i;
  for(i=0; i<4 && src[i]; ++i)
    if( src[i] != ' ' )
      *p++ = (src[i] >= 'A' && src[i] <= 'Z') ? (src[i] + 'a' - 'A') : src[i];
  *p = 0;
  return dst;
}

// the name of a LFO waveform (0..25): off sine tri saw r5..r95 isine itri isaw
static char *ai_lfo_wave_name(char *dst, u8 value)
{
  static const char names[7][6] = { "off", "sine", "tri", "saw", "isine", "itri", "isaw" };
  if( value <= 3 )
    strcpy(dst, names[value]);
  else if( value >= 23 && value <= 25 )
    strcpy(dst, names[value - 23 + 4]);
  else
    sprintf(dst, "r%d", (value - 3) * 5);
  return dst;
}

// kinds of the ai fx keys: how a value is converted into the bits of the CC
#define AI_FX_NUM      0 // raw = value - min
#define AI_FX_PCT5     1 // percent 0..200 in steps of 5: raw = value / 5
#define AI_FX_BOOL     2 // 0|1, one bit
#define AI_FX_BOOL_INV 3 // 0|1, one bit, inverted (bit set = off)
#define AI_FX_DELAY    4 // echo delay name, raw 0..22
#define AI_FX_WAVE     5 // LFO waveform name, raw 0..25
#define AI_FX_PPQN     6 // 1 3 6 12 24 48 96 192 384, raw 0..8
#define AI_FX_FBNOTE   7 // -24..24 or rnd, raw 0..49
#define AI_FX_GROOVE   8 // groove name or number

typedef struct {
  char name[18];
  u8   cc;
  u8   mask;
  u8   kind;
  s16  min;
  s16  max;
} ai_fx_key_t;

static const ai_fx_key_t ai_fx_keys[] = {
  { "echo",             SEQ_CC_ECHO_REPEATS,          0x40, AI_FX_BOOL_INV, 0, 1 },
  { "echo_repeats",     SEQ_CC_ECHO_REPEATS,          0x3f, AI_FX_NUM,      0, 15 },
  { "echo_delay",       SEQ_CC_ECHO_DELAY,            0xff, AI_FX_DELAY,    0, 22 },
  { "echo_vel",         SEQ_CC_ECHO_VELOCITY,         0xff, AI_FX_PCT5,     0, 200 },
  { "echo_fb_vel",      SEQ_CC_ECHO_FB_VELOCITY,      0xff, AI_FX_PCT5,     0, 200 },
  { "echo_fb_note",     SEQ_CC_ECHO_FB_NOTE,          0xff, AI_FX_FBNOTE, -24, 24 },
  { "echo_fb_gate",     SEQ_CC_ECHO_FB_GATELENGTH,    0xff, AI_FX_PCT5,     0, 200 },
  { "echo_fb_ticks",    SEQ_CC_ECHO_FB_TICKS,         0xff, AI_FX_PCT5,     0, 200 },
  { "humanize",         SEQ_CC_HUMANIZE_VALUE,        0xff, AI_FX_NUM,      0, 127 },
  { "humanize_note",    SEQ_CC_HUMANIZE_MODE,         0x01, AI_FX_BOOL,     0, 1 },
  { "humanize_vel",     SEQ_CC_HUMANIZE_MODE,         0x02, AI_FX_BOOL,     0, 1 },
  { "humanize_len",     SEQ_CC_HUMANIZE_MODE,         0x04, AI_FX_BOOL,     0, 1 },
  { "robotize",         SEQ_CC_ROBOTIZE_ACTIVE,       0xff, AI_FX_NUM,      0, 1 },
  { "robotize_prob",    SEQ_CC_ROBOTIZE_PROBABILITY,  0xff, AI_FX_NUM,      0, 31 },
  { "robotize_skip",    SEQ_CC_ROBOTIZE_SKIP_PROBABILITY, 0xff, AI_FX_NUM,  0, 31 },
  { "robotize_oct",     SEQ_CC_ROBOTIZE_OCT,          0xff, AI_FX_NUM,      0, 7 },
  { "robotize_note",    SEQ_CC_ROBOTIZE_NOTE,         0xff, AI_FX_NUM,      0, 15 },
  { "robotize_vel",     SEQ_CC_ROBOTIZE_VEL,          0xff, AI_FX_NUM,      0, 127 },
  { "robotize_len",     SEQ_CC_ROBOTIZE_LEN,          0xff, AI_FX_NUM,      0, 127 },
  { "robotize_sustain", SEQ_CC_ROBOTIZE_SUSTAIN_PROBABILITY, 0xff, AI_FX_NUM, 0, 31 },
  { "robotize_nofx",    SEQ_CC_ROBOTIZE_NOFX_PROBABILITY, 0xff, AI_FX_NUM,  0, 31 },
  { "robotize_echo",    SEQ_CC_ROBOTIZE_ECHO_PROBABILITY, 0xff, AI_FX_NUM,  0, 31 },
  { "robotize_dupl",    SEQ_CC_ROBOTIZE_DUPLICATE_PROBABILITY, 0xff, AI_FX_NUM, 0, 31 },
  { "limit_lower",      SEQ_CC_LIMIT_LOWER,           0xff, AI_FX_NUM,      0, 127 },
  { "limit_upper",      SEQ_CC_LIMIT_UPPER,           0xff, AI_FX_NUM,      0, 127 },
  { "force_scale",      SEQ_CC_MODE_FLAGS,            0x08, AI_FX_BOOL,     0, 1 },
  { "groove",           SEQ_CC_GROOVE_STYLE,          0x3f, AI_FX_GROOVE,   0, SEQ_GROOVE_NUM_PRESETS+SEQ_GROOVE_NUM_TEMPLATES-1 },
  { "groove_value",     SEQ_CC_GROOVE_VALUE,          0xff, AI_FX_NUM,      0, 127 },
  { "groove_track",     SEQ_CC_GROOVE_STYLE,          0x40, AI_FX_BOOL,     0, 1 },
  { "lfo_wave",         SEQ_CC_LFO_WAVEFORM,          0xff, AI_FX_WAVE,     0, 25 },
  { "lfo_amp",          SEQ_CC_LFO_AMPLITUDE,         0xff, AI_FX_NUM,   -128, 127 },
  { "lfo_phase",        SEQ_CC_LFO_PHASE,             0xff, AI_FX_NUM,      0, 99 },
  { "lfo_steps",        SEQ_CC_LFO_STEPS,             0xff, AI_FX_NUM,      1, 256 },
  { "lfo_rst",          SEQ_CC_LFO_STEPS_RST,         0xff, AI_FX_NUM,      1, 256 },
  { "lfo_oneshot",      SEQ_CC_LFO_ENABLE_FLAGS,      0x01, AI_FX_BOOL,     0, 1 },
  { "lfo_clkdiv",       SEQ_CC_LFO_ENABLE_FLAGS,      0x40, AI_FX_BOOL,     0, 1 },
  { "lfo_note",         SEQ_CC_LFO_ENABLE_FLAGS,      0x02, AI_FX_BOOL,     0, 1 },
  { "lfo_vel",          SEQ_CC_LFO_ENABLE_FLAGS,      0x04, AI_FX_BOOL,     0, 1 },
  { "lfo_len",          SEQ_CC_LFO_ENABLE_FLAGS,      0x08, AI_FX_BOOL,     0, 1 },
  { "lfo_cc",           SEQ_CC_LFO_ENABLE_FLAGS,      0x10, AI_FX_BOOL,     0, 1 },
  { "lfo_cc_num",       SEQ_CC_LFO_CC,                0xff, AI_FX_NUM,      0, 127 },
  { "lfo_cc_extra",     SEQ_CC_LFO_ENABLE_FLAGS,      0x20, AI_FX_BOOL_INV, 0, 1 },
  { "lfo_cc_offset",    SEQ_CC_LFO_CC_OFFSET,         0xff, AI_FX_NUM,      0, 127 },
  { "lfo_cc_ppqn",      SEQ_CC_LFO_CC_PPQN,           0xff, AI_FX_PPQN,     0, 8 },
  { "dupl",             SEQ_CC_FX_MIDI_NUM_CHANNELS,  0x40, AI_FX_BOOL_INV, 0, 1 },
  { "dupl_chns",        SEQ_CC_FX_MIDI_NUM_CHANNELS,  0x3f, AI_FX_NUM,      0, 16 },
  { "dupl_first",       SEQ_CC_FX_MIDI_CHANNEL,       0xff, AI_FX_NUM,      1, 16 },
};
#define AI_FX_NUM_KEYS ((int)(sizeof(ai_fx_keys) / sizeof(ai_fx_key_t)))

// further keys of ai cfg (pages MODE, DIRECTION, DIVIDER), same conversion as ai fx
static const ai_fx_key_t ai_cfg_keys[] = {
  { "bus",              SEQ_CC_BUSASG,                0xff, AI_FX_NUM,      1, 4 },
  { "hold",             SEQ_CC_MODE_FLAGS,            0x02, AI_FX_BOOL,     0, 1 },
  { "sort",             SEQ_CC_MODE_FLAGS,            0x01, AI_FX_BOOL_INV, 0, 1 },
  { "restart",          SEQ_CC_MODE_FLAGS,            0x04, AI_FX_BOOL,     0, 1 },
  { "first_note",       SEQ_CC_MODE_FLAGS,            0x20, AI_FX_BOOL,     0, 1 },
  { "step_trg",         SEQ_CC_MODE_FLAGS,            0x40, AI_FX_BOOL,     0, 1 },
  { "sustain",          SEQ_CC_MODE_FLAGS,            0x10, AI_FX_BOOL,     0, 1 },
  { "fwd",              SEQ_CC_STEPS_FORWARD,         0xff, AI_FX_NUM,      1, 8 },
  { "back",             SEQ_CC_STEPS_JMPBCK,          0xff, AI_FX_NUM,      0, 7 },
  { "replay",           SEQ_CC_STEPS_REPLAY,          0xff, AI_FX_NUM,      1, 8 },
  { "repeat",           SEQ_CC_STEPS_REPEAT,          0xff, AI_FX_NUM,      0, 16 },
  { "skip",             SEQ_CC_STEPS_SKIP,            0xff, AI_FX_NUM,      0, 16 },
  { "interval",         SEQ_CC_STEPS_RS_INTERVAL,     0xff, AI_FX_NUM,      1, 64 },
  { "sync_measure",     SEQ_CC_CLKDIV_FLAGS,          0x01, AI_FX_BOOL,     0, 1 },
  { "manual",           SEQ_CC_CLKDIV_FLAGS,          0x04, AI_FX_BOOL,     0, 1 },
};
#define AI_CFG_NUM_KEYS ((int)(sizeof(ai_cfg_keys) / sizeof(ai_fx_key_t)))

// a groove name in lower case without spaces, e.g. "shuffle", "inv.shuffle", "custom#1"
static char *ai_groove_name(char *dst, u8 groove)
{
  const char *src = (groove == 0) ? "off" : SEQ_GROOVE_NameGet(groove);
  char *p = dst;
  int i;
  for(i=0; i<12 && src[i]; ++i)
    if( src[i] != ' ' )
      *p++ = (src[i] >= 'A' && src[i] <= 'Z') ? (src[i] + 'a' - 'A') : src[i];
  *p = 0;
  return dst;
}

// a note value as step length: <1|2|4|8|16|32|64>[t|d]; returns the ticks or -1, *triplets 0/1
static s32 ai_div_parse(const char *str, int *triplets)
{
  char buffer[4];
  int len = strlen(str);
  char suffix = (len > 1 && (str[len-1] == 't' || str[len-1] == 'd')) ? str[len-1] : 0;
  s32 n, ticks;

  if( len < 1 || len > 3 || (len - (suffix ? 1 : 0)) < 1 )
    return -1;
  memcpy(buffer, str, len - (suffix ? 1 : 0));
  buffer[len - (suffix ? 1 : 0)] = 0;
  if( ai_parse_int(buffer, &n) < 0 || n < 1 || n > 64 || (n & (n-1)) )
    return -1;
  ticks = 1536 / n; // whole note = 4 * 384 ticks
  *triplets = suffix == 't';
  if( suffix == 't' )
    ticks = ticks * 2 / 3;
  else if( suffix == 'd' )
    ticks = ticks * 3 / 2;
  return ticks;
}

// the note value of a step length, or "-" if there is none
static char *ai_div_name(char *dst, int ticks, int triplets)
{
  int n;
  for(n=1; n<=64; n*=2) {
    int base = 1536 / n;
    if( triplets ? (base * 2 / 3 == ticks && (base % 3) == 0) : (base == ticks) ) {
      sprintf(dst, "%d%s", n, triplets ? "t" : "");
      return dst;
    }
    if( !triplets && base * 3 / 2 == ticks && (base % 2) == 0 ) {
      sprintf(dst, "%dd", n);
      return dst;
    }
  }
  strcpy(dst, "-");
  return dst;
}

// prints the keys of a table as key=value lines, a new line for each group (prefix up to '_')
// or when the line gets long; with group_lines=0 only when the line gets long
static void ai_print_keys(void *_output_function, u8 track, const ai_fx_key_t *keys, int num_keys, u8 group_lines);

static u8 ai_mask_shift(u8 mask)
{
  u8 shift = 0;
  while( mask && !(mask & 1) ) {
    mask >>= 1;
    ++shift;
  }
  return shift;
}

// the current value of a key as text
static char *ai_fx_value_str(char *dst, u8 track, const ai_fx_key_t *k)
{
  u8 raw = (SEQ_CC_Get(track, k->cc) & k->mask) >> ai_mask_shift(k->mask);

  switch( k->kind ) {
  case AI_FX_PCT5:     sprintf(dst, "%d", raw * 5); break;
  case AI_FX_BOOL:     sprintf(dst, "%d", raw ? 1 : 0); break;
  case AI_FX_BOOL_INV: sprintf(dst, "%d", raw ? 0 : 1); break;
  case AI_FX_DELAY:    ai_echo_delay_name(dst, raw); break;
  case AI_FX_WAVE:     ai_lfo_wave_name(dst, raw); break;
  case AI_FX_PPQN:     sprintf(dst, "%d", raw ? (3 << (raw-1)) : 1); break;
  case AI_FX_GROOVE:   ai_groove_name(dst, raw); break;
  case AI_FX_FBNOTE:
    if( raw >= 49 )
      strcpy(dst, "rnd");
    else
      sprintf(dst, "%d", (int)raw - 24);
    break;
  default:             sprintf(dst, "%d", (int)raw + k->min);
  }
  return dst;
}

// converts the text of a value into the raw value, returns -1 if invalid
static s32 ai_fx_value_parse(const ai_fx_key_t *k, const char *str)
{
  char name[8];
  s32 value;
  int i;

  switch( k->kind ) {
  case AI_FX_DELAY:
    for(i=k->min; i<=k->max; ++i)
      if( strcmp(ai_echo_delay_name(name, i), str) == 0 )
	return i;
    return -1;

  case AI_FX_WAVE:
    for(i=k->min; i<=k->max; ++i)
      if( strcmp(ai_lfo_wave_name(name, i), str) == 0 )
	return i;
    return -1;

  case AI_FX_FBNOTE:
    if( strcmp(str, "rnd") == 0 )
      return 49;
    break;

  case AI_FX_GROOVE: {
    char gname[16];
    for(i=k->min; i<=k->max; ++i)
      if( strcmp(ai_groove_name(gname, i), str) == 0 )
	return i;
  } break;
  }

  if( ai_parse_int(str, &value) < 0 )
    return -1;

  switch( k->kind ) {
  case AI_FX_PPQN:
    for(i=k->min; i<=k->max; ++i)
      if( value == (i ? (3 << (i-1)) : 1) )
	return i;
    return -1;
  case AI_FX_PCT5:
    if( value < k->min || value > k->max )
      return -1;
    return (value + 2) / 5;
  }

  if( value < k->min || value > k->max )
    return -1;
  return value - k->min;
}

static void ai_print_keys(void *_output_function, u8 track, const ai_fx_key_t *keys, int num_keys, u8 group_lines)
{
  void (*out)(char *format, ...) = _output_function;
  char line[100];
  char value[16];
  int len = 0;
  int i;

  for(i=0; i<num_keys; ++i) {
    const char *name = keys[i].name;
    int prefix = strcspn(name, "_");
    int item_len = strlen(name) + 1 + strlen(ai_fx_value_str(value, track, &keys[i]));
    if( len && ((group_lines && (strncmp(line, name, prefix) != 0 || (line[prefix] != '=' && line[prefix] != '_'))) ||
		len + 1 + item_len > 80) ) {
      out("%s", line);
      len = 0;
    }
    len += sprintf(&line[len], "%s%s=%s", len ? " " : "", name, value);
  }
  if( len )
    out("%s", line);
}

// further lines of ai info: note value of the steps, transpose in semitones, MODE and DIRECTION keys
static void ai_info_cfg(void *_output_function, u8 track)
{
  void (*out)(char *format, ...) = _output_function;
  seq_cc_trk_t *tcc = &seq_cc_trk[track];
  char div[8];
  int semi = (tcc->transpose_semi >= 8) ? (tcc->transpose_semi - 16) : tcc->transpose_semi;
  int oct = (tcc->transpose_oct >= 8) ? (tcc->transpose_oct - 16) : tcc->transpose_oct;

  out("div=%s semitones=%d",
      ai_div_name(div, (tcc->clkdiv.value + 1) * (tcc->clkdiv.TRIPLETS ? 4 : 6), tcc->clkdiv.TRIPLETS),
      12*oct + semi);
  ai_print_keys(out, track, ai_cfg_keys, AI_CFG_NUM_KEYS, 0);
}

// ai fx <track> [<key>=<value> ...]
// without keys: prints all FX values; all keys are checked before anything is changed
#define AI_FX_MAX 16
static s32 ai_fx(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  u8 key[AI_FX_MAX];
  u8 raw[AI_FX_MAX];
  int num = 0;
  char *word;
  int i;

  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    char *value_str = strchr(word, '=');
    s32 value;
    if( value_str == NULL ) {
      out("#end error expected <key>=<value>: '%s'", word);
      return -1;
    }
    *value_str++ = 0;

    for(i=0; i<AI_FX_NUM_KEYS; ++i)
      if( strcmp(ai_fx_keys[i].name, word) == 0 )
	break;
    if( i >= AI_FX_NUM_KEYS ) {
      out("#end error unknown key '%s' (ai help)", word);
      return -1;
    }
    if( (value = ai_fx_value_parse(&ai_fx_keys[i], value_str)) < 0 ) {
      out("#end error %s: invalid value '%s'", word, value_str);
      return -1;
    }
    if( num >= AI_FX_MAX ) {
      out("#end error too many keys (max. %d)", AI_FX_MAX);
      return -1;
    }
    key[num] = i;
    raw[num++] = value;
  }

  if( num ) {
    for(i=0; i<num; ++i) {
      const ai_fx_key_t *k = &ai_fx_keys[key[i]];
      u8 old = SEQ_CC_Get(track, k->cc);
      u8 bits = raw[i];
      if( k->kind == AI_FX_BOOL_INV )
	bits = bits ? 0 : 1;
      SEQ_CC_Set(track, k->cc, (old & ~k->mask) | ((bits << ai_mask_shift(k->mask)) & k->mask));
    }
  } else {
    ai_print_keys(out, track, ai_fx_keys, AI_FX_NUM_KEYS, 1);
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
  u8 cc_mask[AI_CFG_MAX];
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
    } else if( strcmp(word, "div") == 0 ) {
      int t;
      if( (ticks = ai_div_parse(value_str, &t)) < 0 ) {
	out("#end error div: expected 1, 2, 4, 8, 16, 32 or 64, optional t (triplet) or d (dotted)");
	return -1;
      }
      triplets = t;
      continue;
    } else if( strcmp(word, "semitones") == 0 ) {
      // split into octave and semitones (-8..7), like the TRANSPOSE page
      s32 t, o;
      if( ai_parse_int(value_str, &t) < 0 || t < -104 || t > 87 ) {
	out("#end error semitones: expected -104..87");
	return -1;
      }
      o = (t >= -8 && t <= 7) ? 0 : ((t + 8 + 120) / 12 - 10); // floor((t+8)/12)
      if( num + 2 > AI_CFG_MAX ) {
	out("#end error too many keys (max. %d)", AI_CFG_MAX);
	return -1;
      }
      cc[num] = SEQ_CC_TRANSPOSE_OCT; cc_mask[num] = 0xff; cc_value[num++] = o & 0xf;
      cc[num] = SEQ_CC_TRANSPOSE_SEMI; cc_mask[num] = 0xff; cc_value[num++] = (t - 12*o) & 0xf;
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
      // keys of the MODE, DIRECTION and DIVIDER pages
      for(i=0; i<AI_CFG_NUM_KEYS; ++i)
	if( strcmp(ai_cfg_keys[i].name, word) == 0 )
	  break;
      if( i >= AI_CFG_NUM_KEYS ) {
	out("#end error unknown key '%s'", word);
	return -1;
      }
      if( (value = ai_fx_value_parse(&ai_cfg_keys[i], value_str)) < 0 ) {
	out("#end error %s: invalid value '%s'", word, value_str);
	return -1;
      }
      if( num >= AI_CFG_MAX ) {
	out("#end error too many keys (max. %d)", AI_CFG_MAX);
	return -1;
      }
      if( ai_cfg_keys[i].kind == AI_FX_BOOL_INV )
	value = value ? 0 : 1;
      cc[num] = ai_cfg_keys[i].cc;
      cc_mask[num] = ai_cfg_keys[i].mask;
      cc_value[num++] = value;
      continue;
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
    cc_mask[num] = 0xff;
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
    cc_mask[num] = 0xff;
    cc_value[num++] = clkdiv.value;
    cc[num] = SEQ_CC_CLKDIV_FLAGS; // only the triplet flag (sync_measure/manual are separate keys)
    cc_mask[num] = 0x02;
    cc_value[num++] = clkdiv.TRIPLETS;
  }

  for(i=0; i<num; ++i) {
    u8 old = SEQ_CC_Get(track, cc[i]);
    SEQ_CC_Set(track, cc[i], (old & ~cc_mask[i]) | ((cc_value[i] << ai_mask_shift(cc_mask[i])) & cc_mask[i]));
  }
  for(i=0; i<16; ++i)
    if( preset_layers & (1 << i) )
      SEQ_LAYER_CopyParLayerPreset(track, i);

  out("#end ok");
  return 0;
}

// ai global [bpm=<2.5..300>] [ramp=<0..99>] [scale=<n>] [root=keyb|C..B]
// without keys: prints the values; all keys are checked before anything is changed
// the values are not stored on the SD card (only with the session/config by "store")
static s32 ai_global(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  int bpm10 = -1, ramp = -1, scale = -1, root = -1;
  char *word;

  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    char *value_str = strchr(word, '=');
    s32 value;
    if( value_str == NULL ) {
      out("#end error expected <key>=<value>: '%s'", word);
      return -1;
    }
    *value_str++ = 0;

    if( strcmp(word, "bpm") == 0 ) {
      // <n> or <n>.<d>
      char *dot = strchr(value_str, '.');
      s32 frac = 0, ok = 1;
      if( dot ) {
	*dot++ = 0;
	if( dot[0] >= '0' && dot[0] <= '9' && !dot[1] )
	  frac = dot[0] - '0';
	else
	  ok = 0;
      }
      if( !ok || ai_parse_int(value_str, &value) < 0 || value < 0 || value > 300 ||
	  (value = value * 10 + frac) < 25 || value > 3000 ) {
	out("#end error bpm: expected 2.5..300.0 (one decimal)");
	return -1;
      }
      bpm10 = value;
    } else if( strcmp(word, "ramp") == 0 ) {
      if( ai_parse_int(value_str, &value) < 0 || value < 0 || value > 99 ) {
	out("#end error ramp: expected 0..99 (seconds)");
	return -1;
      }
      ramp = value;
    } else if( strcmp(word, "scale") == 0 ) {
      if( ai_parse_int(value_str, &value) < 0 || value < 0 || value >= SEQ_SCALE_NumGet() ) {
	out("#end error scale: expected 0..%d (ai list scales)", SEQ_SCALE_NumGet()-1);
	return -1;
      }
      scale = value;
    } else if( strcmp(word, "root") == 0 ) {
      if( (root = ai_find_name(&ai_root_names[0][0], sizeof(ai_root_names[0]), 13, value_str)) < 0 ) {
	out("#end error root: expected keyb, C, C#, D, D#, E, F, F#, G, G#, A, A# or B");
	return -1;
      }
    } else {
      out("#end error unknown key '%s' (bpm ramp scale root)", word);
      return -1;
    }
  }

  if( bpm10 >= 0 && !SEQ_BPM_IsMaster() ) {
    out("#end error bpm: an external MIDI clock sets the tempo (BPM mode slave or auto)");
    return -1;
  }

  if( ramp >= 0 )
    seq_core_bpm_preset_ramp[seq_core_bpm_preset_num] = (float)ramp;
  if( bpm10 >= 0 ) {
    seq_core_bpm_preset_tempo[seq_core_bpm_preset_num] = (float)bpm10 / 10.0;
    SEQ_CORE_BPM_Update(seq_core_bpm_preset_tempo[seq_core_bpm_preset_num], seq_core_bpm_preset_ramp[seq_core_bpm_preset_num]);
  }
  if( scale >= 0 )
    seq_core_global_scale = scale;
  if( root >= 0 )
    seq_core_global_scale_root_selection = root;

  if( bpm10 < 0 && ramp < 0 && scale < 0 && root < 0 ) {
    static const char mode_names[3][7] = { "auto", "master", "slave" };
    int bpm = (int)(SEQ_BPM_EffectiveGet() * 10.0 + 0.5);
    int preset = (int)(seq_core_bpm_preset_tempo[seq_core_bpm_preset_num] * 10.0 + 0.5);
    seq_bpm_mode_t mode = SEQ_BPM_ModeGet();
    char buffer[24];
    out("bpm=%d.%d preset_bpm=%d.%d ramp=%d bpm_mode=%s master=%d preset=%d",
	bpm / 10, bpm % 10, preset / 10, preset % 10,
	(int)seq_core_bpm_preset_ramp[seq_core_bpm_preset_num],
	mode_names[(mode <= 2) ? mode : 0], SEQ_BPM_IsMaster() ? 1 : 0, seq_core_bpm_preset_num + 1);
    out("scale=%d root=%s name=%s", seq_core_global_scale,
	ai_root_names[(seq_core_global_scale_root_selection <= 12) ? seq_core_global_scale_root_selection : 0],
	ai_trim(buffer, SEQ_SCALE_NameGet(seq_core_global_scale), 20));
  }

  out("#end ok");
  return 0;
}

// ai list scales|grooves|delays|waves
static s32 ai_list(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *what = strtok_r(NULL, " \t", brkt);
  char buffer[24];
  int i;

  if( what && strcmp(what, "scales") == 0 ) {
    for(i=0; i<SEQ_SCALE_NumGet(); ++i)
      out("scale=%d name=%s", i, ai_trim(buffer, SEQ_SCALE_NameGet(i), 20));
  } else if( what && strcmp(what, "grooves") == 0 ) {
    for(i=0; i<SEQ_GROOVE_NUM_PRESETS+SEQ_GROOVE_NUM_TEMPLATES; ++i)
      out("groove=%d name=%s", i, ai_groove_name(buffer, i));
  } else if( what && strcmp(what, "groove") == 0 ) {
    // ai list groove <n|name>: delay (ticks), length and velocity offsets per step;
    // + and - stand for +/- groove_value (the intensity)
    const ai_fx_key_t *k = NULL;
    const seq_groove_entry_t *g;
    s32 groove;
    int row;
    for(i=0; i<AI_FX_NUM_KEYS; ++i)
      if( ai_fx_keys[i].kind == AI_FX_GROOVE )
	k = &ai_fx_keys[i];
    char *arg = strtok_r(NULL, " \t", brkt);
    if( k == NULL || arg == NULL || (groove = ai_fx_value_parse(k, arg)) < 0 ) {
      out("#end error expected ai list groove <number|name> (ai list grooves)");
      return -1;
    }
    g = (groove >= SEQ_GROOVE_NUM_PRESETS) ? &seq_groove_templates[groove - SEQ_GROOVE_NUM_PRESETS] : &seq_groove_presets[groove];
    out("groove=%d name=%s steps=%d", groove, ai_groove_name(buffer, groove), g->num_steps);
    for(row=0; row<3; ++row) {
      static const char row_names[3][9] = { "delay", "length", "velocity" };
      const s8 *v = (row == 0) ? g->add_step_delay : ((row == 1) ? g->add_step_length : g->add_step_velocity);
      char line[100];
      int len = sprintf(line, "%s:", row_names[row]);
      for(i=0; i<g->num_steps && i<16; ++i) {
	if( v[i] == 127 )
	  len += sprintf(&line[len], " +");
	else if( v[i] == -128 )
	  len += sprintf(&line[len], " -");
	else
	  len += sprintf(&line[len], " %d", v[i]);
      }
      out("%s", line);
    }
  } else if( what && strcmp(what, "delays") == 0 ) {
    // in the order of the FX ECHO page
    for(i=0; i<=22; ++i) {
      u8 value = SEQ_CORE_Echo_MapUserToInternal(i);
      out("echo_delay=%s", ai_echo_delay_name(buffer, value));
    }
  } else if( what && strncmp(what, "chords", 6) == 0 && what[6] >= '1' && what[6] <= '3' && !what[7] ) {
    // chord sets 0..2 of the layer types chord1, chord2, chord3: name and intervals from the root
    // chord1/chord2: the value is <A..P|a..p>/<octave>, octave 2 = root C-2 (48), 3 = C-3 (60)
    u8 set = what[6] - '1';
    int num = SEQ_CHORD_NumGet(set);
    for(i=(set == 2) ? 1 : 0; i<num; ++i) {
      char keys[24];
      int k, len = 0;
      u8 chord = (set == 2) ? i : (i | (2 << 5)); // octave 2: root 48
      keys[0] = 0;
      for(k=0; k<6; ++k) {
	s32 note = SEQ_CHORD_NoteGet(k, set, chord);
	if( note < 0 )
	  break;
	len += sprintf(&keys[len], "%s%d", k ? "," : "", (int)note - 48);
      }
      // SEQ_CHORD_NameGet() returns "------" for index 0
      const char *name = (i == 0) ? ((set == 0) ? "Maj.I" : "Pwr5") : SEQ_CHORD_NameGet(set, i);
      if( set == 2 )
	out("chord3=%d name=%s keys=%s", i, ai_trim(buffer, name, 6), keys);
      else
	out("chord%d=%c name=%s keys=%s", set+1, ((i & 0x10) ? 'a' : 'A') + (i & 0x0f), ai_trim(buffer, name, 6), keys);
    }
  } else if( what && strcmp(what, "waves") == 0 ) {
    for(i=0; i<=25; ++i)
      out("lfo_wave=%s", ai_lfo_wave_name(buffer, i));
  } else {
    out("#end error expected scales, grooves, groove <n>, delays, waves, chords1, chords2 or chords3");
    return -1;
  }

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
    out("    div=<16|8t|8d|..> semitones sync_measure manual bus hold sort restart first_note");
    out("    step_trg sustain fwd back replay repeat skip interval (see ai info <track>)");
    out("  ai fx <track> [<key>=<value> ...]: show or set the track effects (echo humanize");
    out("    robotize limit force_scale groove lfo dupl); keys: the output of ai fx <track>");
    out("  ai global [bpm=<2.5..300>] [ramp=<s>] [scale=<n>] [root=keyb|C..B]: show or set");
    out("  ai list scales|grooves|delays|waves|chords1|chords2|chords3: names of the values");
    out("  ai list groove <n|name>: delay, length and velocity offsets of a groove style");
    out("  values of par layers: numbers, or chord1/2 A/2, roll 3D10, roll2 4x24, nth Pl4,");
    out("    probability 75%%, root C#, scale s3, - (off) as shown by ai get");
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

  if( strcmp(cmd, "global") == 0 )
    return ai_global(out, brkt);

  if( strcmp(cmd, "list") == 0 )
    return ai_list(out, brkt);

  if( strcmp(cmd, "fx") == 0 ) {
    if( (track = ai_get_track(strtok_r(NULL, separators, brkt))) < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    return ai_fx(out, track, brkt);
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
