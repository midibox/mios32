// $Id$
//! \defgroup MIOS32_SDCARD
//!
//! SD Card is accessed via SPI1 (J16) or alternatively via SPI2 (J8/9)
//! A bitbanging solution (for using alternative ports) will be provided later.
//!
//! The card has to be supplied with 3.3V!
//!
//! The SDIO peripheral is not used to ensure compatibility with "mid density"
//! devices of the STM32 family, and future derivatives != STM32
//!
//! MIOS32_SDCARD_Init(0) has to be called only once to initialize the driver.
//!
//! MIOS32_SDCARD_CheckAvailable() should be called to connect with the SD Card. 
//! If 0 is returned, it can be assumed that no SD Card is connected. 
//! The function can be called periodically from a low priority task to retry
//! a connection, resp. for an auto-detection during runtime
//!
//! MIOS32_SDCARD_SectorRead/SectorWrite allow to read/write a 512 byte sector.
//!
//! If such an access returns an error, it can be assumed that the SD Card has
//! been disconnected during the transfer.
//!
//! Since DMA is used for serial transfers, Reading/Writing a sector typically
//! takes ca. 500 uS, accordingly the achievable transfer rate is ca. 1 MByte/s
//! (8 MBit/s)
//!
//! 08 Jan 2009: Modified by philetaylor to add MMC and HCSD support also added
//! a first attempt at using a mutex to allow sharing of SPI0 between SD cards and 
//! ENC28J60 ethernet. If used in this way, SD card must be inserted at poweron and
//! will not be recognised if inserted after. Hopefully a fix will be found for this!
//! \{
/* ==========================================================================
 *
 *  Copyright (C) 2008 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
// Include files
/////////////////////////////////////////////////////////////////////////////

#include <mios32.h>

// this module can be optionally disabled in a local mios32_config.h file (included from mios32.h)
#if !defined(MIOS32_DONT_USE_SDCARD)


/////////////////////////////////////////////////////////////////////////////
// Local definitions
/////////////////////////////////////////////////////////////////////////////

#if !defined(MIOS32_SDCARD_MUTEX_TAKE)
#define MIOS32_SDCARD_MUTEX_TAKE {}
#define MIOS32_SDCARD_MUTEX_GIVE {}
#endif

// optionally called while waiting for the card after a sector has been written.
// This can take more than 100 mS, e.g. a RTOS based application can execute
// other tasks meanwhile (the SPI port mustn't be used by them -> mutex)
#if !defined(MIOS32_SDCARD_BUSY_HOOK)
#define MIOS32_SDCARD_BUSY_HOOK {}
#endif


// SPI prescaler used for fast transfers
#ifndef MIOS32_SDCARD_SPI_PRESCALER
#if MIOS32_SYS_CPU_FREQUENCY < 80000000
# define MIOS32_SDCARD_SPI_PRESCALER MIOS32_SPI_PRESCALER_4
#else
// for LPC17 module
# define MIOS32_SDCARD_SPI_PRESCALER MIOS32_SPI_PRESCALER_8
#endif
#endif



/* Definitions for MMC/SDC command */
#define SDCMD_GO_IDLE_STATE		(0x40+0)	
#define SDCMD_GO_IDLE_STATE_CRC	0x95

#define SDCMD_SEND_OP_COND		(0x40+1)
#define SDCMD_SEND_OP_COND_CRC	0xf9

#define SDCMD_SEND_OP_COND_SDC	(0xC0+41)
#define SDCMD_SEND_OP_COND_SDC_CRC	0xff 

#define SDCMD_READ_OCR			(0x40+58)
#define SDCMD_READ_OCR_CRC		0xff 

#define SDCMD_APP_CMD			(0x40+55)
#define SDCMD_APP_CMD_CRC		0xff 

#define SDCMD_SEND_IF_COND		(0x40+8)
#define SDCMD_SEND_IF_COND_CRC	0x87

#define SDCMD_SEND_CSD			(0x40+9)
#define SDCMD_SEND_CSD_CRC      0xff

#define SDCMD_SEND_CID	        (0x40+10)
#define SDCMD_SEND_CID_CRC      0xff

#define SDCMD_SEND_STATUS		(0x40+13)
#define SDCMD_SEND_STATUS_CRC	0xaf

#define SDCMD_READ_SINGLE_BLOCK	(0x40+17)
#define SDCMD_READ_SINGLE_BLOCK_CRC 0xff

#define SDCMD_READ_MULTIPLE_BLOCK	(0x40+18)
#define SDCMD_READ_MULTIPLE_BLOCK_CRC 0xff

#define SDCMD_STOP_TRANSMISSION		(0x40+12)
#define SDCMD_STOP_TRANSMISSION_CRC	0xff

#define SDCMD_SET_BLOCKLEN		(0x40+16)
#define SDCMD_SET_BLOCKLEN_CRC 	0xff

#define SDCMD_WRITE_SINGLE_BLOCK (0x40+24)
#define SDCMD_WRITE_SINGLE_BLOCK_CRC 0xff


/* Card type flags (CardType) */
#define CT_MMC				0x01
#define CT_SD1				0x02
#define CT_SD2				0x04
#define CT_SDC				(CT_SD1|CT_SD2)
#define CT_BLOCK			0x08
static u8 CardType;

// state of MIOS32_SDCARD_ReadStreamBegin()
#define READ_STREAM_OFF       0 // each sector is read with its own command
#define READ_STREAM_ENABLED   1 // next sector will be read with SDCMD_READ_MULTIPLE_BLOCK
#define READ_STREAM_ONGOING   2 // card is selected and sends read_stream_next_sector
static u8 read_stream;
static u32 read_stream_next_sector;

static void MIOS32_SDCARD_ReadStreamStop(void);

/////////////////////////////////////////////////////////////////////////////
//! Initializes SPI pins and peripheral to access MMC/SD Card
//! \param[in] mode currently only mode 0 supported
//! \return < 0 if initialisation failed
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_Init(u32 mode)
{
  // currently only mode 0 supported
  if( mode != 0 )
    return -1; // unsupported mode
	
  MIOS32_SDCARD_MUTEX_TAKE;
  // ensure that fast pin drivers are activated
  MIOS32_SPI_IO_Init(MIOS32_SDCARD_SPI, MIOS32_SPI_PIN_DRIVER_STRONG);

  // init SPI port for slow frequency access (ca. 0.3 MBit/s)
  MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SPI_PRESCALER_256);

  MIOS32_SDCARD_MUTEX_GIVE;
 
  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! Connects to SD Card
//! \return < 0 if initialisation sequence failed
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_PowerOn(void)
{
  s32 status = 0;
  int i;

  MIOS32_SDCARD_MUTEX_TAKE;
  // ensure that chip select line deactivated
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value

  // init SPI port for slow frequency access (ca. 0.3 MBit/s)
  MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SPI_PRESCALER_256);

  // send 80 clock cycles to start up
  for(i=0; i<10; ++i)
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  // activate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 0); // spi, rc_pin, pin_value

  // wait for 1 mS
  MIOS32_DELAY_Wait_uS(1000);

  // send CMD0 to reset the media
  if( (status=MIOS32_SDCARD_SendSDCCmd(SDCMD_GO_IDLE_STATE, 0, SDCMD_GO_IDLE_STATE_CRC)) < 0 ) 
    goto error;
  
  CardType=0;

  // A card is detected, what type is it? Use SEND_IF_COND (CMD8) to find out
  if ((status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_IF_COND, 0x1AA, SDCMD_SEND_IF_COND_CRC)) == 0x01aa ) { 
	// SDHC Card Detected.

	// We now check to see if we should use block mode or byte mode. Command is SEND_OP_COND_SDC (ACMD41) with HCS (bit 30) set
	for (i=0;i<16384;i++) 
	  if((status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_OP_COND_SDC, 0x01<<30, SDCMD_SEND_OP_COND_SDC_CRC)) == 0 ) 
		break;

	if(i < 16384) { 
	  status=MIOS32_SDCARD_SendSDCCmd(SDCMD_READ_OCR, 0, SDCMD_READ_OCR_CRC);
	  CardType=((status>>24) & 0x40)  ? CT_SD2 | CT_BLOCK : CT_SD2;
	  status=0;
	} else {
		// We waited long enough!
	    status = -2;
    }
  } else { // Card is SDv1 or MMC. 
  
	//MMC will accept ACMD41 (SDv1 won't and requires CMD1) so send ACMD41 first and then CMD1 if that fails
	if ((status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_OP_COND_SDC, 0, SDCMD_SEND_OP_COND_SDC_CRC)) <= 1 ) 
	  CardType=CT_SD1; 
	else 
      CardType=CT_MMC;
	  
	for (i=0;i<16384;i++) {

	  if (CardType==CT_SD1)
		status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_OP_COND_SDC, 0, SDCMD_SEND_OP_COND_SDC_CRC);
	  else 
	    status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_OP_COND, 0, SDCMD_SEND_OP_COND_CRC);
		
	  if (status<0){
		break;
	  }
	  if (status==0)
		break;
	}
	
	// The block size should already be 512 bytes but re-initialize just in case (ignore if it fails)
    MIOS32_SDCARD_SendSDCCmd(SDCMD_SET_BLOCKLEN, 512, SDCMD_SEND_OP_COND_CRC);
  }
  

  if( i == 16384 || CardType==0 ) 
    status=-2; // the last loop timed out or the cardtype was not detected...
error:
  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value

  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SDCARD_MUTEX_GIVE;
  return status; // Status should be 0 if nothing went wrong!
}


/////////////////////////////////////////////////////////////////////////////
//! Disconnects from SD Card
//! \return < 0 on errors
//! \todo not implemented yet
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_PowerOff(void)
{
  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! If SD card was previously available: Checks if the SD Card is still 
//! available by sending the STATUS command.<BR>
//! This takes ca. 10 uS
//!
//! If SD card was previously not available: Checks if the SD Card is
//! available by sending the IDLE command at low speed.<BR>
//! This takes ca. 500 uS!<BR>
//! Once we got a positive response, MIOS32_SDCARD_PowerOn() will be 
//! called by this function to initialize the card completely.
//!
//! Example for Connection/Disconnection detection:
//! \code
//! // this function is called each second from a low-priority task
//! // If multiple tasks are accessing the SD card, add a semaphore/mutex
//! //  to avoid IO access collisions with other tasks!
//! u8 sdcard_available;
//! s32 SEQ_FILE_CheckSDCard(void)
//! {
//!   // check if SD card is available
//!   // High speed access if the card was previously available
//!   u8 prev_sdcard_available = sdcard_available;
//!   sdcard_available = MIOS32_SDCARD_CheckAvailable(prev_sdcard_available);
//! 
//!   if( sdcard_available && !prev_sdcard_available ) {
//!     // SD Card has been connected
//! 
//!     // now it's possible to read/write sectors
//! 
//!   } else if( !sdcard_available && prev_sdcard_available ) {
//!     // SD Card has been disconnected
//! 
//!     // here you can notify your application about this state
//!   }
//! 
//!   return 0; // no error
//! }
//! \endcode
//! \param[in] was_available should only be set if the SD card was previously available
//! \return 0 if no response from SD Card
//! \return 1 if SD card is accessible
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_CheckAvailable(u8 was_available)
{
  s32 ret;
  MIOS32_SDCARD_MUTEX_TAKE;
  
  if( was_available ) {
    // init SPI port for fast frequency access (ca. 18 MBit/s)
    // this is required for the case that the SPI port is shared with other devices
    MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SDCARD_SPI_PRESCALER);
    // activate chip select
    MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 0); // spi, rc_pin, pin_value

    // send STATUS command to check if media is available
    ret=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_STATUS, 0, SDCMD_SEND_STATUS_CRC);

  } else {

    // ensure that SPI interface is clocked at low speed
    MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SPI_PRESCALER_256);

    // deactivate chip select
    MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value
    // send 80 clock cycles to start up
	u8 i;
    for(i=0; i<10; ++i)
       MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    // activate chip select
    MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 0); // spi, rc_pin, pin_value

    // send CMD0 to reset the media
    if( (ret=(MIOS32_SDCARD_SendSDCCmd(SDCMD_GO_IDLE_STATE, 0, SDCMD_GO_IDLE_STATE_CRC))) < 0 ) 
	  goto not_available;
		
    // deactivate chip select
    MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value

    MIOS32_SDCARD_MUTEX_GIVE;  
    // run power-on sequence (negative return = not available)
    ret=MIOS32_SDCARD_PowerOn();

  }

not_available:
  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value
  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SDCARD_MUTEX_GIVE;  

  return (ret == 0) ? 1 : 0; // 1=available, 0=not available.
}


/////////////////////////////////////////////////////////////////////////////
//! Sends command to SD card
//! \param[in] cmd SD card command
//! \param[in] addr 32bit address
//! \param[in] crc precalculated CRC
//! \return >= 0x00 if command has been sent successfully (contains received byte)
//! \return -1 if no response from SD Card (timeout)
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_SendSDCCmd(u8 cmd, u32 addr, u8 crc)
{
  int i;
  s32 ret;

  // the card accepts no other command while it sends consecutive sectors
  if( read_stream == READ_STREAM_ONGOING )
    MIOS32_SDCARD_ReadStreamStop();

  if (cmd & 0x80) {	/* ACMD<n> is the command sequence of CMD55-CMD<n> */
	cmd &= 0x7F;
	ret = MIOS32_SDCARD_SendSDCCmd(SDCMD_APP_CMD, 0,SDCMD_APP_CMD_CRC);
	if (ret > 1) return ret;
  }
  // activate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 0); // spi, rc_pin, pin_value

  // transfer to card
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, (u8)cmd);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, (addr >> 24) & 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, (addr >> 16) & 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, (addr >>  8) & 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, (addr >>  0) & 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, crc);

  u8 timeout = 0;

  if( cmd == SDCMD_SEND_STATUS ) {

  // one dummy read
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

    // read two bytes (only last value will be returned)
    ret=MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    ret=MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

    // all-one read: we expect that SD card is not connected: notify timeout!
    if( ret == 0xff )
      timeout = 1;
	  
  } else {
    // wait for standard R1 response
    for(i=0; i<8; ++i) {
      if( (ret=MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff)) != 0xff )
	    break;
    }
    if( i == 8 )
      timeout = 1;
  }
  
  if ((cmd == SDCMD_SEND_IF_COND || cmd == SDCMD_READ_OCR) && timeout!=1){
  
	// This is a 4 byte R3 or R7 response.
    ret=(MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff)<<24);
    ret|=(MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff)<<16);
    ret|=(MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff)<<8);
    ret|=(MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff)<<0);
	
  } 

  // required clocking (see spec)
  // not for CID/CSD: a fast card already sends the start token of the data block with
  // the next byte, it would get lost
  if( timeout || (cmd != SDCMD_SEND_CID && cmd != SDCMD_SEND_CSD) )
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  // deactivate chip-select on timeout, and return error code
  if( timeout ) {
    MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value

	// Send dummy byte once deactivated to drop cards DO
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    return -1;
  }
  
  // else return received value - don't deactivate chip select or mutex (for continuous access)
  return ret;
}


/////////////////////////////////////////////////////////////////////////////
//! Reads 512 bytes from selected sector
//! \param[in] sector 32bit sector
//! \param[in] *buffer pointer to 512 byte buffer
//! \return 0 if whole sector has been successfully read
//! \return -error if error occured during read operation:<BR>
//! <UL>
//!   <LI>Bit 0              - In idle state if 1
//!   <LI>Bit 1              - Erase Reset if 1
//!   <LI>Bit 2              - Illgal Command if 1
//!   <LI>Bit 3              - Com CRC Error if 1
//!   <LI>Bit 4              - Erase Sequence Error if 1
//!   <LI>Bit 5              - Address Error if 1
//!   <LI>Bit 6              - Parameter Error if 1
//!   <LI>Bit 7              - Not used, always '0'
//! </UL>
//! \return -256 if timeout during command has been sent
//! \return -257 if timeout while waiting for start token
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_SectorRead(u32 sector, u8 *buffer)
{
  s32 status = 0;
  int i;
  u8 token = 0xff;
  u32 addr = (CardType & CT_BLOCK) ? sector : (sector * 512);

  MIOS32_SDCARD_MUTEX_TAKE;

retry:
  if( read_stream != READ_STREAM_ONGOING || sector != read_stream_next_sector ) {
    // init SPI port for fast frequency access (ca. 18 MBit/s)
    // this is required for the case that the SPI port is shared with other devices
    MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SDCARD_SPI_PRESCALER);

    if( read_stream )
      status = MIOS32_SDCARD_SendSDCCmd(SDCMD_READ_MULTIPLE_BLOCK, addr, SDCMD_READ_MULTIPLE_BLOCK_CRC);
    else
      status = MIOS32_SDCARD_SendSDCCmd(SDCMD_READ_SINGLE_BLOCK, addr, SDCMD_READ_SINGLE_BLOCK_CRC);

    if( status ) {
      status=(status < 0) ? -256 : status; // return timeout indicator or error flags
      goto error;
    }

    if( read_stream )
      read_stream = READ_STREAM_ONGOING;
  }

  // wait for start token of the data block
  for(i=0; i<65536; ++i) { // TODO: check if sufficient
    token = MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    if( token != 0xff )
      break;
  }
  if( i == 65536 || (read_stream && token != 0xfe) ) {
    status= -257;
    goto error;
  }

  // read 512 bytes via DMA
#ifdef MIOS32_SDCARD_TASK_SUSPEND_HOOK
  MIOS32_SPI_TransferBlock(MIOS32_SDCARD_SPI, NULL, buffer, 512, MIOS32_SDCARD_TASK_RESUME_HOOK);
  MIOS32_SDCARD_TASK_SUSPEND_HOOK();
#else
  MIOS32_SPI_TransferBlock(MIOS32_SDCARD_SPI, NULL, buffer, 512, NULL);
#endif

  // read (and ignore) CRC
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  if( read_stream ) {
    // the card stays selected and continues with the next sector
    read_stream_next_sector = sector + 1;
    MIOS32_SDCARD_MUTEX_GIVE;
    return 0; // no error
  }

  // required for clocking (see spec)
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

error:
  if( read_stream ) {
    // consecutive sectors can't be read: try again with a command for each sector
    MIOS32_SDCARD_ReadStreamStop();
    read_stream = READ_STREAM_OFF;
    goto retry;
  }

  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value

  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SDCARD_MUTEX_GIVE;
  return status; 
}


/////////////////////////////////////////////////////////////////////////////
//! Speeds up MIOS32_SDCARD_SectorRead() for consecutive sectors.
//!
//! The card needs typically 0.5..1 mS until it sends the first byte of a sector.
//! Between MIOS32_SDCARD_ReadStreamBegin() and MIOS32_SDCARD_ReadStreamEnd() this is only
//! required for the first one of consecutive sectors, because they are requested with a single
//! command. Other sectors can be read (and written) as well, but they aren't faster.
//!
//! The SPI port is allocated (MIOS32_SDCARD_MUTEX_TAKE) until MIOS32_SDCARD_ReadStreamEnd() is
//! called, which has to be done by the same task! Don't wait for other tasks or mutexes
//! meanwhile, and don't access other devices which are connected to the same SPI port.
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_ReadStreamBegin(void)
{
  MIOS32_SDCARD_MUTEX_TAKE;
  read_stream = READ_STREAM_ENABLED;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! Stops the transfer which has been started after MIOS32_SDCARD_ReadStreamBegin(),
//! and releases the SPI port
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_ReadStreamEnd(void)
{
  MIOS32_SDCARD_ReadStreamStop();
  read_stream = READ_STREAM_OFF;
  MIOS32_SDCARD_MUTEX_GIVE;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Help function: stops the transfer of consecutive sectors and deselects the card
/////////////////////////////////////////////////////////////////////////////
static void MIOS32_SDCARD_ReadStreamStop(void)
{
  int i;

  if( read_stream == READ_STREAM_ONGOING ) {
    // (MIOS32_SDCARD_SendSDCCmd() can't be used: the card still sends data, which would be taken as response)
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, SDCMD_STOP_TRANSMISSION);
    for(i=0; i<4; ++i)
      MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0x00);
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, SDCMD_STOP_TRANSMISSION_CRC);

    // ignore stuff byte
    MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

    // wait for standard R1 response
    for(i=0; i<8; ++i) {
      if( !(MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff) & 0x80) )
	break;
    }

    // wait until card isn't busy anymore
    for(i=0; i<65536; ++i) {
      if( MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff) == 0xff )
	break;
    }

    read_stream = READ_STREAM_ENABLED;
  }

  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value
  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
}


/////////////////////////////////////////////////////////////////////////////
//! Writes 512 bytes into selected sector
//! \param[in] sector 32bit sector
//! \param[in] *buffer pointer to 512 byte buffer
//! \return 0 if whole sector has been successfully read
//! \return -error if error occured during read operation:<BR>
//! <UL>
//!   <LI>Bit 0              - In idle state if 1
//!   <LI>Bit 1              - Erase Reset if 1
//!   <LI>Bit 2              - Illgal Command if 1
//!   <LI>Bit 3              - Com CRC Error if 1
//!   <LI>Bit 4              - Erase Sequence Error if 1
//!   <LI>Bit 5              - Address Error if 1
//!   <LI>Bit 6              - Parameter Error if 1
//!   <LI>Bit 7              - Not used, always '0'
//! </UL>
//! \return -256 if timeout during command has been sent
//! \return -257 if write operation not accepted
//! \return -258 if timeout during write operation
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_SectorWrite(u32 sector, u8 *buffer)
{
  s32 status = 0;
  int i;

  MIOS32_SDCARD_MUTEX_TAKE;

  if (!(CardType & CT_BLOCK))
	sector *= 512;

  // init SPI port for fast frequency access (ca. 18 MBit/s)
  // this is required for the case that the SPI port is shared with other devices
  MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SDCARD_SPI_PRESCALER);

  if( (status=MIOS32_SDCARD_SendSDCCmd(SDCMD_WRITE_SINGLE_BLOCK, sector, SDCMD_WRITE_SINGLE_BLOCK_CRC)) ) {
    status=(status < 0) ? -256 : status; // return timeout indicator or error flags
    goto error;
  }  

  // send start token
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xfe);

  // send 512 bytes of data via DMA
#ifdef MIOS32_SDCARD_TASK_SUSPEND_HOOK
  MIOS32_SPI_TransferBlock(MIOS32_SDCARD_SPI, buffer, NULL, 512, MIOS32_SDCARD_TASK_RESUME_HOOK);
  MIOS32_SDCARD_TASK_SUSPEND_HOOK();
#else
  MIOS32_SPI_TransferBlock(MIOS32_SDCARD_SPI, buffer, NULL, 512, NULL);
#endif

  // send CRC
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  // read response
  u8 response = MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  if( (response & 0x0f) != 0x5 ) {
    status= -257;
    goto error;
  }

  // wait for write completion
  for(i=0; i<32*65536; ++i) { // TODO: check if sufficient
    u8 ret = MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    if( ret != 0x00 )
      break;
    MIOS32_SDCARD_BUSY_HOOK;
  }
  if( i == 32*65536 ) {

    status= -258;
    goto error;
  }

  // required for clocking (see spec)
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

error:
  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value
  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  MIOS32_SDCARD_MUTEX_GIVE;

  return status;
}


/////////////////////////////////////////////////////////////////////////////
//! Reads the CID informations from SD Card
//! \param[in] *cid pointer to buffer which holds the CID informations
//! \return 0 if the informations haven been successfully read
//! \return -error if error occured during read operation
//! \return -256 if timeout during command has been sent
//! \return -257 if timeout while waiting for start token
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_CIDRead(mios32_sdcard_cid_t *cid)
{
  s32 status = 0;
  int i;

  // init SPI port for fast frequency access (ca. 18 MBit/s)
  // this is required for the case that the SPI port is shared with other devices
  MIOS32_SDCARD_MUTEX_TAKE;

  MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SDCARD_SPI_PRESCALER);

  if( (status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_CID, 0, SDCMD_SEND_CID_CRC)) ) {
    status=(status < 0) ? -256 : status; // return timeout indicator or error flags
    goto error;
  }  
	
  // wait for start token of the data block
  for(i=0; i<65536; ++i) { // TODO: check if sufficient
    u8 ret = MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    if( ret != 0xff )
      break;
  }
  if( i == 65536 ) {
    status= -257;
    goto error;
  }

  // read 16 bytes via DMA
  u8 cid_buffer[16];
  MIOS32_SPI_TransferBlock(MIOS32_SDCARD_SPI, NULL, cid_buffer, 16, NULL);

  // read (and ignore) CRC
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  // required for clocking (see spec)
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);


  // sort returned informations into CID structure
  // from STM Mass Storage example
  /* Byte 0 */
  cid->ManufacturerID = cid_buffer[0];
  /* Byte 1 */
  cid->OEM_AppliID = cid_buffer[1] << 8;
  /* Byte 2 */
  cid->OEM_AppliID |= cid_buffer[2];
  /* Byte 3..7 */
  for(i=0; i<5; ++i)
    cid->ProdName[i] = cid_buffer[3+i];
  cid->ProdName[5] = 0; // string terminator
  /* Byte 8 */
  cid->ProdRev = cid_buffer[8];
  /* Byte 9 */
  cid->ProdSN = cid_buffer[9] << 24;
  /* Byte 10 */
  cid->ProdSN |= cid_buffer[10] << 16;
  /* Byte 11 */
  cid->ProdSN |= cid_buffer[11] << 8;
  /* Byte 12 */
  cid->ProdSN |= cid_buffer[12];
  /* Byte 13 */
  cid->Reserved1 |= (cid_buffer[13] & 0xF0) >> 4;
  /* Byte 14 */
  cid->ManufactDate = (cid_buffer[13] & 0x0F) << 8;
  /* Byte 15 */
  cid->ManufactDate |= cid_buffer[14];
  /* Byte 16 */
  cid->msd_CRC = (cid_buffer[15] & 0xFE) >> 1;
  cid->Reserved2 = 1;

error:
  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value
  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SDCARD_MUTEX_GIVE;

  return status;
}

/////////////////////////////////////////////////////////////////////////////
//! Reads the CSD informations from SD Card
//! \param[in] *csd pointer to buffer which holds the CSD informations
//! \return 0 if the informations haven been successfully read
//! \return -error if error occured during read operation
//! \return -256 if timeout during command has been sent
//! \return -257 if timeout while waiting for start token
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_SDCARD_CSDRead(mios32_sdcard_csd_t *csd)
{
  s32 status = 0;
  int i;
  
  MIOS32_SDCARD_MUTEX_TAKE;

  // init SPI port for fast frequency access (ca. 18 MBit/s)
  // this is required for the case that the SPI port is shared with other devices
  MIOS32_SPI_TransferModeInit(MIOS32_SDCARD_SPI, MIOS32_SPI_MODE_CLK1_PHASE1, MIOS32_SDCARD_SPI_PRESCALER);

  if( (status=MIOS32_SDCARD_SendSDCCmd(SDCMD_SEND_CSD, 0, SDCMD_SEND_CSD_CRC)) ) {
    status=(status < 0) ? -256 : status; // return timeout indicator or error flags
    goto error;
  }
  // wait for start token of the data block
  for(i=0; i<65536; ++i) { // TODO: check if sufficient
    u8 ret = MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
    if( ret != 0xff )
      break;
  }
  if( i == 65536 ) {
    status= -257;
    goto error;
  }

  // read 16 bytes via DMA
  u8 csd_buffer[16];
  MIOS32_SPI_TransferBlock(MIOS32_SDCARD_SPI, NULL, csd_buffer, 16, NULL);

  // read (and ignore) CRC
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  // required for clocking (see spec)
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);

  // sort returned informations into CSD structure
  // from STM Mass Storage example
  /* Byte 0 */
  
  csd->CSDStruct = (csd_buffer[0] & 0xC0) >> 6;
  csd->SysSpecVersion = (csd_buffer[0] & 0x3C) >> 2;
  csd->Reserved1 = csd_buffer[0] & 0x03;
  /* Byte 1 */
  csd->TAAC = csd_buffer[1] ;
  /* Byte 2 */
  csd->NSAC = csd_buffer[2];
  /* Byte 3 */
  csd->MaxBusClkFrec = csd_buffer[3];
  /* Byte 4 */
  csd->CardComdClasses = csd_buffer[4] << 4;
  /* Byte 5 */
  csd->CardComdClasses |= (csd_buffer[5] & 0xF0) >> 4;
  csd->RdBlockLen = csd_buffer[5] & 0x0F;
  /* Byte 6 */
  csd->PartBlockRead = (csd_buffer[6] & 0x80) >> 7;
  csd->WrBlockMisalign = (csd_buffer[6] & 0x40) >> 6;
  csd->RdBlockMisalign = (csd_buffer[6] & 0x20) >> 5;
  csd->DSRImpl = (csd_buffer[6] & 0x10) >> 4;
  csd->Reserved2 = 0; /* Reserved */
  
  if (csd->CSDStruct != 1) { //SD V1
	csd->DeviceSize = (csd_buffer[6] & 0x03) << 10;
	/* Byte 7 */
	csd->DeviceSize |= (csd_buffer[7]) << 2;
	/* Byte 8 */
	csd->DeviceSize |= (csd_buffer[8] & 0xC0) >> 6;
	csd->MaxRdCurrentVDDMin = (csd_buffer[8] & 0x38) >> 3;
	csd->MaxRdCurrentVDDMax = (csd_buffer[8] & 0x07);
    /* Byte 9 */
    csd->MaxWrCurrentVDDMin = (csd_buffer[9] & 0xE0) >> 5;
    csd->MaxWrCurrentVDDMax = (csd_buffer[9] & 0x1C) >> 2;
    csd->DeviceSizeMul = (csd_buffer[9] & 0x03) << 1;
    /* Byte 10 */
    csd->DeviceSizeMul |= (csd_buffer[10] & 0x80) >> 7;
  } else { // SD V2
	/* Byte 7 */
    csd->DeviceSize = (csd_buffer[7] & 0x03)<<16;
	/* Byte 8 */
    csd->DeviceSize |= (csd_buffer[8] & 0xff)<<8;
    /* Byte 9 */
    csd->DeviceSize |= csd_buffer[9] & 0xff;
	// These are not supported/required on v2 cards.
	csd->MaxRdCurrentVDDMin=0; 
	csd->MaxRdCurrentVDDMax=0;
	csd->MaxWrCurrentVDDMin=0;
	csd->MaxWrCurrentVDDMax=0;
	csd->DeviceSizeMul= (csd_buffer[10]) << 4 ;
  }
   
  /* Byte 10 continued */
  csd->EraseGrSize = (csd_buffer[10] & 0x7C) >> 2;
  csd->EraseGrMul = (csd_buffer[10] & 0x03) << 3;
  /* Byte 11 */
  csd->EraseGrMul |= (csd_buffer[11] & 0xE0) >> 5;
  csd->WrProtectGrSize = (csd_buffer[11] & 0x1F);
  /* Byte 12 */
  csd->WrProtectGrEnable = (csd_buffer[12] & 0x80) >> 7;
  csd->ManDeflECC = (csd_buffer[12] & 0x60) >> 5;
  csd->WrSpeedFact = (csd_buffer[12] & 0x1C) >> 2;
  csd->MaxWrBlockLen = (csd_buffer[12] & 0x03) << 2;
  /* Byte 13 */
  csd->MaxWrBlockLen |= (csd_buffer[13] & 0xc0) >> 6;
  csd->WriteBlockPaPartial = (csd_buffer[13] & 0x20) >> 5;
  csd->Reserved3 = 0;
  csd->ContentProtectAppli = (csd_buffer[13] & 0x01);
  /* Byte 14 */
  csd->FileFormatGrouop = (csd_buffer[14] & 0x80) >> 7;
  csd->CopyFlag = (csd_buffer[14] & 0x40) >> 6;
  csd->PermWrProtect = (csd_buffer[14] & 0x20) >> 5;
  csd->TempWrProtect = (csd_buffer[14] & 0x10) >> 4;
  csd->FileFormat = (csd_buffer[14] & 0x0C) >> 2;
  csd->ECC = (csd_buffer[14] & 0x03);
  /* Byte 15 */
  csd->msd_CRC = (csd_buffer[15] & 0xFE) >> 1;
  csd->Reserved4 = 1;

error:
  // deactivate chip select
  MIOS32_SPI_RC_PinSet(MIOS32_SDCARD_SPI, MIOS32_SDCARD_SPI_RC_PIN, 1); // spi, rc_pin, pin_value
  // Send dummy byte once deactivated to drop cards DO
  MIOS32_SPI_TransferByte(MIOS32_SDCARD_SPI, 0xff);
  MIOS32_SDCARD_MUTEX_GIVE;

  return status; 
}


//! \}

#endif /* MIOS32_DONT_USE_SDCARD */

