// $Id$
/*
 * FreeRTOS Tasks
 * only used by MIOS32 build, as a Cocoa based Task handling is used on MacOS
 *
 * ==========================================================================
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

#include "uip_task.h"

#include "tasks.h"


/////////////////////////////////////////////////////////////////////////////
// Global variables
/////////////////////////////////////////////////////////////////////////////

// for mutual exclusive SD Card access between different tasks
// The mutex is handled with MUTEX_SDCARD_TAKE and MUTEX_SDCARD_GIVE
// macros inside the application, which contain a different implementation 
// for emulation
xSemaphoreHandle xSDCardSemaphore;

// Mutex for MIDI IN/OUT handler
xSemaphoreHandle xMIDIINSemaphore;
xSemaphoreHandle xMIDIOUTSemaphore;

// Mutex for LCD access
xSemaphoreHandle xLCDSemaphore;

// Mutex for J16 access (SDCard/Ethernet)
xSemaphoreHandle xJ16Semaphore;


/////////////////////////////////////////////////////////////////////////////
// Local types
/////////////////////////////////////////////////////////////////////////////


/////////////////////////////////////////////////////////////////////////////
// Local definitions
/////////////////////////////////////////////////////////////////////////////

#define PRIORITY_TASK_MIDI		 ( tskIDLE_PRIORITY + 4 )
#define PRIORITY_TASK_PERIOD1MS		 ( tskIDLE_PRIORITY + 2 )
#define PRIORITY_TASK_PERIOD1MS_LOW_PRIO ( tskIDLE_PRIORITY + 2 )

// priority of uIP task defined in uip_task.c (-> using 3)


/////////////////////////////////////////////////////////////////////////////
// Local Prototypes
/////////////////////////////////////////////////////////////////////////////
static void TASK_MIDI(void *pvParameters);
static void TASK_Period1mS(void *pvParameters);
static void TASK_Period1mS_LowPrio(void *pvParameters);


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

// set while the task which holds MIDIOUT waits for the SD Card
static volatile u8 midiout_holder_waits_for_sdcard;

// last time (in ms, lower 8 bits) when other tasks got CPU time during a long SD Card access
static u8 sdcard_break_ms;

 
/////////////////////////////////////////////////////////////////////////////
// Initialize all tasks
/////////////////////////////////////////////////////////////////////////////
s32 TASKS_Init(u32 mode)
{
  // create semaphores
  xSDCardSemaphore = xSemaphoreCreateRecursiveMutex();
  xMIDIINSemaphore = xSemaphoreCreateRecursiveMutex();
  xMIDIOUTSemaphore = xSemaphoreCreateRecursiveMutex();
  xLCDSemaphore = xSemaphoreCreateRecursiveMutex();
  xJ16Semaphore = xSemaphoreCreateRecursiveMutex();
  // TODO: here we could check for NULL and bring MBSEQ into halt state

  // start tasks (sizes are defined in mios32_config.h and have to be observed with the avstack.pl tool)
  xTaskCreate(TASK_MIDI,              "MIDI",         (MIDI_TASK_STACK_SIZE)/4,              NULL, PRIORITY_TASK_MIDI, NULL);
  xTaskCreate(TASK_Period1mS,         "Period1mS",    (PERIOD1MS_TASK_STACK_SIZE)/4,         NULL, PRIORITY_TASK_PERIOD1MS, NULL);
  xTaskCreate(TASK_Period1mS_LowPrio, "Period1mS_LP", (PERIOD1MS_LOWPRIO_TASK_STACK_SIZE)/4, NULL, PRIORITY_TASK_PERIOD1MS_LOW_PRIO, NULL);

#if !defined(MIOS32_DONT_USE_OSC)
    // finally init the uIP task
  UIP_TASK_Init(0);
#endif

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// This task is called periodically each mS as well
// it handles sequencer and MIDI events
/////////////////////////////////////////////////////////////////////////////
static void TASK_MIDI(void *pvParameters)
{
  portTickType xLastExecutionTime;

  // Initialise the xLastExecutionTime variable on task entry
  xLastExecutionTime = xTaskGetTickCount();

  while( 1 ) {
    vTaskDelayUntil(&xLastExecutionTime, 1 / portTICK_RATE_MS);

    // skip delay gap if we had to wait for more than 5 ticks to avoid 
    // unnecessary repeats until xLastExecutionTime reached xTaskGetTickCount() again
    portTickType xCurrentTickCount = xTaskGetTickCount();
    if( xLastExecutionTime < (xCurrentTickCount-5) )
      xLastExecutionTime = xCurrentTickCount;

    // continue in application hook
    SEQ_TASK_MIDI();
  }
}


/////////////////////////////////////////////////////////////////////////////
// This task is called periodically each mS
/////////////////////////////////////////////////////////////////////////////
static void TASK_Period1mS(void *pvParameters)
{
  portTickType xLastExecutionTime;

  // Initialise the xLastExecutionTime variable on task entry
  xLastExecutionTime = xTaskGetTickCount();

  while( 1 ) {
    vTaskDelayUntil(&xLastExecutionTime, 1 / portTICK_RATE_MS);

    // skip delay gap if we had to wait for more than 5 ticks to avoid 
    // unnecessary repeats until xLastExecutionTime reached xTaskGetTickCount() again
    portTickType xCurrentTickCount = xTaskGetTickCount();
    if( xLastExecutionTime < (xCurrentTickCount-5) )
      xLastExecutionTime = xCurrentTickCount;

    // continue in application hook
    SEQ_TASK_Period1mS();
  }
}


/////////////////////////////////////////////////////////////////////////////
// This task is called periodically each mS with low priority
/////////////////////////////////////////////////////////////////////////////
static void TASK_Period1mS_LowPrio(void *pvParameters)
{
  u16 ms_ctr = 0;

  while( 1 ) {
    // using vTaskDelay instead of vTaskDelayUntil, since a periodical execution
    // isn't required, and this task could be invoked too often if it was blocked
    // for a long time
    vTaskDelay(1 / portTICK_RATE_MS);

    // continue in application hook
    SEQ_TASK_Period1mS_LowPrio();

    // 1 second task
    if( ++ms_ctr >= 1000 ) {
      ms_ctr = 0;
      // continue in application hook
      SEQ_TASK_Period1S();
    }
  }
}


/////////////////////////////////////////////////////////////////////////////
// Called after each access to the SD Card (J16), and while waiting for the card
// (see MIOS32_SDCARD_BUSY_HOOK in mios32_config.h)
// If another task waited for a mutex (e.g. TASK_MIDI for MIDIOUT while a message
// was sent), the task which copies files has inherited its priority. FreeRTOS
// doesn't restore the original priority before the task has released all mutexes.
// Since it holds SDCARD, this would only happen at the end of the copy operation.
// Meanwhile the tasks with the same or a lower priority would get no CPU time:
// MIDI IN, USB, network, buttons. Therefore: a short break each 2 ms.
/////////////////////////////////////////////////////////////////////////////
void TASKS_SDCard_Break(void)
{
  if( (u8)((u8)xTaskGetTickCount() - sdcard_break_ms) < 2 )
    return;

  // inherited priority? Always the case if a task other than TASK_MIDI has its priority. The tasks
  // Period1mS and Period1mS_LP can also inherit the priority of MIDI_Hooks, Hooks and uIP
  u8 priority = uxTaskPriorityGet(NULL);
  u8 inherited = priority == PRIORITY_TASK_MIDI || (priority > PRIORITY_TASK_PERIOD1MS && pcTaskGetName(NULL)[0] == 'P');

  xTaskHandle task = xTaskGetCurrentTaskHandle();
  if( inherited &&
      xSemaphoreGetMutexHolder(xSDCardSemaphore) == task &&
      xSemaphoreGetMutexHolder(xMIDIOUTSemaphore) != task && // TASK_MIDI, or a task for which it has to wait
      !midiout_holder_waits_for_sdcard ) {
    vTaskDelay(1);
    sdcard_break_ms = (u8)xTaskGetTickCount();
  }
}


/////////////////////////////////////////////////////////////////////////////
// functions to access J16 semaphore
// see also mios32_config.h
/////////////////////////////////////////////////////////////////////////////
void TASKS_J16SemaphoreTake(void)
{
  if( xJ16Semaphore != NULL )
    MUTEX_J16_TAKE;
}

void TASKS_J16SemaphoreGive(void)
{
  if( xJ16Semaphore != NULL ) {
    MUTEX_J16_GIVE;
    TASKS_SDCard_Break();
  }
}


/////////////////////////////////////////////////////////////////////////////
// functions to access the SD Card and MIDI OUT mutex
// see also mios32_config.h and tasks.h
//
// The order is MIDIOUT, SDCARD: TASK_MIDI holds MIDIOUT all the time and loads
// patterns, songs and MIDI files. But a task which uses the SD Card for a long
// time (e.g. to copy a session) can't hold MIDIOUT meanwhile, because the
// sequencer would stop, and it has to send (debug) messages from time to time.
// Therefore: if the holder of MIDIOUT waits for the SD Card, the task which
// holds the SD Card is allowed to send without MIDIOUT. Nobody else can send at
// this moment, and the waiting task can't continue before the SD Card is
// released. Without this both tasks would wait for each other endlessly.
/////////////////////////////////////////////////////////////////////////////
void TASKS_MUTEX_SDCARD_Take(void)
{
  if( xSemaphoreTakeRecursive(xSDCardSemaphore, 0) == pdTRUE )
    return;

  u8 holds_midiout = xSemaphoreGetMutexHolder(xMIDIOUTSemaphore) == xTaskGetCurrentTaskHandle();
  if( holds_midiout )
    midiout_holder_waits_for_sdcard = 1;

  while( xSemaphoreTakeRecursive(xSDCardSemaphore, (portTickType)1) != pdTRUE );

  if( holds_midiout )
    midiout_holder_waits_for_sdcard = 0;
}

static s32 TASKS_MIDIOUT_IsLent(void)
{
  return midiout_holder_waits_for_sdcard && xSemaphoreGetMutexHolder(xSDCardSemaphore) == xTaskGetCurrentTaskHandle();
}

void TASKS_MUTEX_MIDIOUT_Take(void)
{
  if( xMIDIOUTSemaphore ) {
    do {
      if( TASKS_MIDIOUT_IsLent() )
	return; // TASKS_MUTEX_MIDIOUT_Give() has no effect in this case, because this task isn't the holder
    } while( xSemaphoreTakeRecursive(xMIDIOUTSemaphore, (portTickType)1) != pdTRUE );
  }
}

// The same situation, but the uIP task waits for the SD Card since it has received
// an OSC message: the UDP buffer is in use, nothing can be sent via OSC
// (called by osc_server.c while it waits for the UIP mutex: the packet is dropped)
int TASKS_OSC_SendBlocked(void)
{
#if !defined(MIOS32_DONT_USE_OSC)
  return TASKS_MIDIOUT_IsLent() &&
    xSemaphoreGetMutexHolder(xUIPSemaphore) == xSemaphoreGetMutexHolder(xMIDIOUTSemaphore);
#else
  return 0;
#endif
}

void TASKS_MUTEX_MIDIOUT_Give(void) { MUTEX_MIDIOUT_GIVE; }
