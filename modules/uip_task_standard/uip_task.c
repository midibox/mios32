// $Id$
/*
 * uIP handler as FreeRTOS task
 *
 * Framework taken from $MIOS32_PATH/modules/uip/doc/example-mainloop-with-arp.c
 *
 * ==========================================================================
 *
 *  Copyright (C) 2009 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
// Include files
/////////////////////////////////////////////////////////////////////////////
#include <mios32.h>

#if !defined(MIOS32_DONT_USE_OSC)

#include <FreeRTOS.h>
#include <task.h>
#include <queue.h>

//#include "app.h"

#include "uip.h"
#include "uip_arp.h"
#include "network-device.h"
#include "timer.h"

#include "uip_task.h"
//#include "telnetd.h"
#include "osc_server.h"
#include "osc_client.h"
#include "dhcpc.h"

#if OSC_SERVER_ESP8266_ENABLED
#include <esp8266.h>
#endif


/////////////////////////////////////////////////////////////////////////////
// for optional debugging messages via MIOS32_MIDI_SendDebug*
/////////////////////////////////////////////////////////////////////////////

#define DEBUG_VERBOSE_LEVEL 1

#ifndef DEBUG_MSG
# define DEBUG_MSG MIOS32_MIDI_SendDebugMessage
#endif


/////////////////////////////////////////////////////////////////////////////
// Task Priorities
/////////////////////////////////////////////////////////////////////////////

#define PRIORITY_TASK_UIP		( tskIDLE_PRIORITY + 3 )


// for mutual exclusive access to uIP functions
// The mutex is handled with MUTEX_UIP_TAKE and MUTEX_UIP_GIVE macros
xSemaphoreHandle xUIPSemaphore;


/////////////////////////////////////////////////////////////////////////////
// Local defines
/////////////////////////////////////////////////////////////////////////////

#define BUF ((struct uip_eth_hdr *)&uip_buf[0])

// messages which will be printed once MUTEX_UIP has been released
#define PRINT_REQ_DHCP_INIT  (1 << 0)
#define PRINT_REQ_DHCP_LEASE (1 << 1)
#define PRINT_REQ_IP         (1 << 2)
#define PRINT_REQ_OSC_FAILED (1 << 3)


/////////////////////////////////////////////////////////////////////////////
// Local prototypes
/////////////////////////////////////////////////////////////////////////////
static void UIP_TASK_Handler(void *pvParameters);
static s32 UIP_TASK_StartServices(void);
static s32 UIP_TASK_StopServices(void);
static s32 UIP_TASK_SendDebugMessage_IP(void);
static void UIP_TASK_DHCP_Init(void);
static void UIP_TASK_PrintMessages(void);


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////
static u8 services_running;
static u8 dhcp_enabled = 1;
static u8 udp_monitor_level;
static volatile u8 dhcp_init_req; // set by any task, handled by the uIP task
static u8 print_req;              // only used by the uIP task
static u32 my_ip_address = MY_IP_ADDRESS;
static u32 my_netmask = MY_NETMASK;
static u32 my_gateway = MY_GATEWAY;


/////////////////////////////////////////////////////////////////////////////
// Initialize the uIP task
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_Init(u32 mode)
{
  if( mode > 0 )
    return -1; // only mode 0 supported yet

  // initialize OSC client (in distance to OSC server: only once after startup...)
  OSC_CLIENT_Init(0);

  xUIPSemaphore = xSemaphoreCreateRecursiveMutex();

  xTaskCreate(UIP_TASK_Handler, "uIP", UIP_TASK_STACK_SIZE/4, NULL, PRIORITY_TASK_UIP, NULL);

  services_running = 0;

  udp_monitor_level = UDP_MONITOR_LEVEL_0_OFF;

#if OSC_SERVER_ESP8266_ENABLED
  // init ESP8266
  ESP8266_Init(0);
  ESP8266_InitUart(UART2, 115200); // MIDI IN/OUT 3 port is sacrificed
#endif

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Init function for presets (read before UIP_TASKS_Init()
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_InitFromPresets(u8 _dhcp_enabled, u32 _my_ip_address, u32 _my_netmask, u32 _my_gateway)
{
  dhcp_enabled = _dhcp_enabled;
  my_ip_address = _my_ip_address;
  my_netmask = _my_netmask;
  my_gateway = _my_gateway;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// The uIP Task is executed each mS
/////////////////////////////////////////////////////////////////////////////
static void UIP_TASK_Handler(void *pvParameters)
{
  int i;
  struct timer periodic_timer, arp_timer;

  // take over exclusive access to UIP functions
  MUTEX_UIP_TAKE;

  // init uIP timers
  timer_set(&periodic_timer, CLOCK_SECOND / 2);
  timer_set(&arp_timer, CLOCK_SECOND * 10);

  // init the network driver
  network_device_init();

  // init uIP
  uip_init();
  uip_arp_init();

  // set my ethernet address
  unsigned char *mac_addr = network_device_mac_addr();
  {
    int i;
    for(i=0; i<6; ++i)
      uip_ethaddr.addr[i] = mac_addr[i];
  }

  // enable dhcp mode (can be changed during runtime)
  UIP_TASK_DHCP_Init();

  // release exclusive access to UIP functions
  MUTEX_UIP_GIVE;

#if 0
  // wait until HW config has been loaded
  do {
    vTaskDelay(1 / portTICK_RATE_MS);
  } while( !SEQ_FILE_HW_ConfigLocked() );
#endif

  // Initialise the xLastExecutionTime variable on task entry
  portTickType xLastExecutionTime = xTaskGetTickCount();

  // endless loop
  while( 1 ) {
#if 0
    do {
      vTaskDelayUntil(&xLastExecutionTime, 1 / portTICK_RATE_MS);
    } while( TASK_MSD_EnableGet() ); // don't service ethernet if MSD mode enabled for faster transfer speed
#else
    vTaskDelayUntil(&xLastExecutionTime, 1 / portTICK_RATE_MS);
#endif

#if UIP_TASK_MIDIOUT_BEFORE_UIP
    // received OSC messages are handled by the application while MUTEX_UIP is taken.
    // If it sends MIDI there, MIDIOUT has to be taken before UIP like in all other tasks,
    // otherwise two tasks can wait for each other endlessly.
    // Only done if a packet has been received: MIDIOUT shouldn't be blocked while this task
    // waits for the ENC28J60, which can share the SPI port with the SD Card
    u8 packet_waiting = 0;
    if( network_device_available() ) {
      MUTEX_UIP_TAKE;
      packet_waiting = network_device_packet_waiting();
      MUTEX_UIP_GIVE;
    }

    if( packet_waiting ) {
      UIP_TASK_MUTEX_RECEIVE_TAKE;
      UIP_TASK_MUTEX_MIDIOUT_TAKE;
    }
#else
    const u8 packet_waiting = 1; // checked by network_device_read()
#endif

    // take over exclusive access to UIP functions
    MUTEX_UIP_TAKE;

    if( !(clock_time_tick() % 100) ) {
      // each 100 mS: check availablility of network device
#if defined(MIOS32_BOARD_MBHP_CORE_LPC17) || defined(MIOS32_BOARD_LPCXPRESSO)
      network_device_check();
      // TK: on STM32 no auto-detection for MBSEQ for best performance if no MBHP_ETH module connected
      // the user has to reboot MBSEQ to restart module detection
#endif
    }

    // handle requests from other tasks
    if( dhcp_init_req )
      UIP_TASK_DHCP_Init();
    if( OSC_SERVER_InitHandler() < 0 )
      print_req |= PRINT_REQ_OSC_FAILED;

    if( network_device_available() ) {
      uip_len = packet_waiting ? network_device_read() : 0;

      if( uip_len > 0 ) {
	if(BUF->type == HTONS(UIP_ETHTYPE_IP) ) {
	  uip_arp_ipin();
	  uip_input();
	
	  /* If the above function invocation resulted in data that
	     should be sent out on the network, the global variable
	     uip_len is set to a value > 0. */
	  if( uip_len > 0 ) {
	    uip_arp_out();
	    network_device_send();
	  }
	} else if(BUF->type == HTONS(UIP_ETHTYPE_ARP)) {
	  uip_arp_arpin();
	  /* If the above function invocation resulted in data that
	     should be sent out on the network, the global variable
	     uip_len is set to a value > 0. */
	  if(uip_len > 0) {
	    network_device_send();
	  }
	}

      } else if(timer_expired(&periodic_timer)) {
	timer_reset(&periodic_timer);
	for(i = 0; i < UIP_CONNS; i++) {
	  uip_periodic(i);
	  /* If the above function invocation resulted in data that
	     should be sent out on the network, the global variable
	     uip_len is set to a value > 0. */
	  if(uip_len > 0) {
	    uip_arp_out();
	    network_device_send();
	  }
	}

#if UIP_UDP
	for(i = 0; i < UIP_UDP_CONNS; i++) {
	  uip_udp_periodic(i);
	  /* If the above function invocation resulted in data that
	     should be sent out on the network, the global variable
	     uip_len is set to a value > 0. */
	  if(uip_len > 0) {
	    uip_arp_out();
	    network_device_send();
	  }
	}
#endif /* UIP_UDP */
      
	/* Call the ARP timer function every 10 seconds. */
	if(timer_expired(&arp_timer)) {
	  timer_reset(&arp_timer);
	  uip_arp_timer();
	}
      }
    }

    // release exclusive access to UIP functions
    MUTEX_UIP_GIVE;

#if UIP_TASK_MIDIOUT_BEFORE_UIP
    if( packet_waiting ) {
      UIP_TASK_MUTEX_MIDIOUT_GIVE;
      UIP_TASK_MUTEX_RECEIVE_GIVE;
    }
#endif

    // print messages without MUTEX_UIP: a task which sends OSC packets takes the mutexes
    // in the opposite order (MIDIOUT, UIP), this would lead to a deadlock
    if( print_req )
      UIP_TASK_PrintMessages();

#if OSC_SERVER_ESP8266_ENABLED
    // ESP8266 handling
    ESP8266_Periodic_mS();
#endif

  }
}


/////////////////////////////////////////////////////////////////////////////
// used by uIP to print a debug message
/////////////////////////////////////////////////////////////////////////////
void uip_log(char *msg)
{
#if DEBUG_VERBOSE_LEVEL >= 2
  UIP_TASK_MUTEX_MIDIOUT_TAKE;
  DEBUG_MSG(msg);
  UIP_TASK_MUTEX_MIDIOUT_GIVE;
#endif
}


/////////////////////////////////////////////////////////////////////////////
// Called by UDP handler of uIP
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_AppCall(void)
{
  // no TCP service used yet...
  return 0; // no error
}

/////////////////////////////////////////////////////////////////////////////
// Prints current IP settings
/////////////////////////////////////////////////////////////////////////////
static s32 UIP_TASK_SendDebugMessage_IP(void)
{
  uip_ipaddr_t ipaddr;
  uip_gethostaddr(&ipaddr);

#if DEBUG_VERBOSE_LEVEL >= 1
  UIP_TASK_MUTEX_MIDIOUT_TAKE;
  DEBUG_MSG("[UIP_TASK] IP address: %d.%d.%d.%d\n",
	    uip_ipaddr1(ipaddr), uip_ipaddr2(ipaddr),
	    uip_ipaddr3(ipaddr), uip_ipaddr4(ipaddr));

  uip_ipaddr_t netmask;
  uip_getnetmask(&netmask);
  DEBUG_MSG("[UIP_TASK] Netmask: %d.%d.%d.%d\n",
	    uip_ipaddr1(netmask), uip_ipaddr2(netmask),
	    uip_ipaddr3(netmask), uip_ipaddr4(netmask));

  uip_ipaddr_t draddr;
  uip_getdraddr(&draddr);
  DEBUG_MSG("[UIP_TASK] Default Router (Gateway): %d.%d.%d.%d\n",
	    uip_ipaddr1(draddr), uip_ipaddr2(draddr),
	    uip_ipaddr3(draddr), uip_ipaddr4(draddr));
  UIP_TASK_MUTEX_MIDIOUT_GIVE;
#endif

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Prints the requested messages, called by the uIP task without MUTEX_UIP
/////////////////////////////////////////////////////////////////////////////
static void UIP_TASK_PrintMessages(void)
{
  u8 req = print_req;
  print_req = 0;

  UIP_TASK_MUTEX_MIDIOUT_TAKE;

  if( req & PRINT_REQ_DHCP_INIT ) {
    DEBUG_MSG("Init DHCP\n");
#if DEBUG_VERBOSE_LEVEL >= 1
    if( network_device_available() ) // don't print message if ethernet device is not available, the message could confuse "normal users"
      DEBUG_MSG("[UIP_TASK] DHCP Client requests the IP settings...\n");
#endif
  }

  if( req & PRINT_REQ_OSC_FAILED )
    DEBUG_MSG("[OSC_SERVER] FAILED to create connection (no free ports)\n");

  if( req & PRINT_REQ_IP ) {
#if DEBUG_VERBOSE_LEVEL >= 1
    if( !dhcp_enabled && network_device_available() )
      DEBUG_MSG("[UIP_TASK] IP Address statically set:\n");
#endif
    UIP_TASK_SendDebugMessage_IP();
  }

#if DEBUG_VERBOSE_LEVEL >= 1
  if( req & PRINT_REQ_DHCP_LEASE ) {
    // unused settings
    const struct dhcpc_state *s = dhcpc_state_get();
    DEBUG_MSG("[UIP_TASK] Got DNS server %d.%d.%d.%d\n",
	      uip_ipaddr1(s->dnsaddr), uip_ipaddr2(s->dnsaddr),
	      uip_ipaddr3(s->dnsaddr), uip_ipaddr4(s->dnsaddr));
    DEBUG_MSG("[UIP_TASK] Lease expires in %d hours\n",
	      (ntohs(s->lease_time[0])*65536ul + ntohs(s->lease_time[1]))/3600);
  }
#endif

  UIP_TASK_MUTEX_MIDIOUT_GIVE;
}


/////////////////////////////////////////////////////////////////////////////
// Help function: changes an address of uIP (uip_hostaddr, uip_netmask or uip_draddr)
// Can be called from any task, therefore the two halfwords are changed at once
/////////////////////////////////////////////////////////////////////////////
static void UIP_TASK_SetAddress(u16_t *uip_addr, u32 ip)
{
  uip_ipaddr_t ipaddr;
  uip_ipaddr(ipaddr,
	     ((ip)>>24) & 0xff,
	     ((ip)>>16) & 0xff,
	     ((ip)>> 8) & 0xff,
	     ((ip)>> 0) & 0xff);

  MIOS32_IRQ_Disable();
  uip_ipaddr_copy(uip_addr, ipaddr);
  MIOS32_IRQ_Enable();
}


/////////////////////////////////////////////////////////////////////////////
// Help function: sets the addresses for the selected DHCP mode
// (0 as long as the DHCP server hasn't sent them)
/////////////////////////////////////////////////////////////////////////////
static void UIP_TASK_SetAddresses(void)
{
  u8 dhcp = dhcp_enabled;
  UIP_TASK_SetAddress(uip_hostaddr, dhcp ? 0 : my_ip_address);
  UIP_TASK_SetAddress(uip_netmask, dhcp ? 0 : my_netmask);
  UIP_TASK_SetAddress(uip_draddr, dhcp ? 0 : my_gateway);
}


/////////////////////////////////////////////////////////////////////////////
// Configure DHCP mode (can be changed during runtime)
// Can be called from any task: the connections are changed by the uIP task
// (-> UIP_TASK_DHCP_Init). No mutex is taken, so that the caller can hold
// other mutexes.
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_DHCP_EnableSet(u8 _dhcp_enabled)
{
  dhcp_enabled = _dhcp_enabled;

  // the new addresses are visible immediately
  if( dhcp_enabled )
    UIP_TASK_StopServices(); // will be started once we got the IP
  UIP_TASK_SetAddresses();

  dhcp_init_req = 1;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Starts the selected DHCP mode, called by the uIP task with MUTEX_UIP taken
/////////////////////////////////////////////////////////////////////////////
static void UIP_TASK_DHCP_Init(void)
{
  dhcp_init_req = 0; // before the settings are read: changes from now on lead to a new request

  if( dhcp_enabled ) {
    // stop all services, will be started once we got the IP
    UIP_TASK_StopServices();
    UIP_TASK_SetAddresses();

    dhcpc_init(uip_ethaddr.addr, sizeof(uip_ethaddr.addr));
    print_req |= PRINT_REQ_DHCP_INIT;
  } else {
    // no more requests to the DHCP server, its answer would overwrite the static addresses
    dhcpc_stop();
    UIP_TASK_SetAddresses();

    // start services immediately
    UIP_TASK_StartServices();
  }
}

s32 UIP_TASK_DHCP_EnableGet(void)
{
  return dhcp_enabled;
}


/////////////////////////////////////////////////////////////////////////////
// Set/Get IP values
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_IP_AddressSet(u32 ip)
{
  my_ip_address = ip;
  UIP_TASK_SetAddress(uip_hostaddr, ip);

  return 0; // no error
}

s32 UIP_TASK_IP_AddressGet(void)
{
  return my_ip_address;
}

s32 UIP_TASK_IP_EffectiveAddressGet(void)
{
  uip_ipaddr_t ipaddr;
  uip_gethostaddr(&ipaddr);
  return
    (uip_ipaddr1(ipaddr) << 24) |
    (uip_ipaddr2(ipaddr) << 16) |
    (uip_ipaddr3(ipaddr) <<  8) |
    (uip_ipaddr4(ipaddr) <<  0);
}

s32 UIP_TASK_NetmaskSet(u32 mask)
{
  my_netmask = mask;
  UIP_TASK_SetAddress(uip_netmask, mask);

  return 0; // no error
}

s32 UIP_TASK_NetmaskGet(void)
{
  return my_netmask;
}

s32 UIP_TASK_EffectiveNetmaskGet(void)
{
  uip_ipaddr_t ipaddr;
  uip_getnetmask(&ipaddr);
  return
    (uip_ipaddr1(ipaddr) << 24) |
    (uip_ipaddr2(ipaddr) << 16) |
    (uip_ipaddr3(ipaddr) <<  8) |
    (uip_ipaddr4(ipaddr) <<  0);
}

s32 UIP_TASK_GatewaySet(u32 ip)
{
  my_gateway = ip;
  UIP_TASK_SetAddress(uip_draddr, ip);

  return 0; // no error
}

s32 UIP_TASK_GatewayGet(void)
{
  return my_gateway;
}

s32 UIP_TASK_EffectiveGatewayGet(void)
{
  uip_ipaddr_t ipaddr;
  uip_getdraddr(&ipaddr);
  return
    (uip_ipaddr1(ipaddr) << 24) |
    (uip_ipaddr2(ipaddr) << 16) |
    (uip_ipaddr3(ipaddr) <<  8) |
    (uip_ipaddr4(ipaddr) <<  0);
}

/////////////////////////////////////////////////////////////////////////////
// start services
/////////////////////////////////////////////////////////////////////////////
static s32 UIP_TASK_StartServices(void)
{
  // print IP settings
  print_req |= PRINT_REQ_IP;

  // start telnet daemon
  //telnetd_init();

  // start OSC daemon
  OSC_SERVER_Init(0);
  OSC_SERVER_InitHandler();

  // services available now
  services_running = 1;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// stop services
/////////////////////////////////////////////////////////////////////////////
static s32 UIP_TASK_StopServices(void)
{
  // stop all services
  services_running = 0;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Status flag for external functions
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_ServicesRunning(void)
{
  return services_running;
}


/////////////////////////////////////////////////////////////////////////////
// network device connected to core?
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_NetworkDeviceAvailable(void)
{
  return network_device_available();
}


/////////////////////////////////////////////////////////////////////////////
// Called by UDP handler of uIP
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_UDP_AppCall(void)
{
  // DHCP client
  if( uip_udp_conn->rport == HTONS(DHCPC_SERVER_PORT) || uip_udp_conn->rport == HTONS(DHCPC_CLIENT_PORT) ) {
    dhcpc_appcall();

    // monitor option
    if( udp_monitor_level >= UDP_MONITOR_LEVEL_4_ALL )
      UIP_TASK_UDP_MonitorPacket(UDP_MONITOR_RECEIVED, "DHCP"); // should we differ between send/receive?

  } else {
    // OSC Server checks for IP/port locally
    OSC_SERVER_AppCall();

    // MonitorPacket called from OSC_SERVER
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// This function optionally outputs the current UDP packet to the MIOS terminal
/////////////////////////////////////////////////////////////////////////////
extern u16_t uip_slen; // allows to access a variable which is part of uip.c
#define TCPIPBUF ((struct uip_tcpip_hdr *)&uip_buf[UIP_LLH_LEN])
#define UDPBUF ((struct uip_udpip_hdr *)&uip_buf[UIP_LLH_LEN])
s32 UIP_TASK_UDP_MonitorPacket(u8 received, char* prefix)
{
  UIP_TASK_MUTEX_MIDIOUT_TAKE;
  int len;
  if( received ) {
    len = uip_len;

    DEBUG_MSG("[UDP:%s] from %d.%d.%d.%d:%d to port %d (%d bytes)\n", 
	      prefix,
	      (TCPIPBUF->srcipaddr[0]>>0)&0xff, (TCPIPBUF->srcipaddr[0]>>8)&0xff, (TCPIPBUF->srcipaddr[1]>>0)&0xff, (TCPIPBUF->srcipaddr[1]>>8)&0xff,
	      HTONS(UDPBUF->srcport), HTONS(UDPBUF->destport),
	      len);
  } else {
    len = uip_slen;

    DEBUG_MSG("[UDP:%s] to %d.%d.%d.%d:%d from port %d (%d bytes)\n", 
	      prefix,
	      (TCPIPBUF->srcipaddr[0]>>0)&0xff, (TCPIPBUF->srcipaddr[0]>>8)&0xff, (TCPIPBUF->srcipaddr[1]>>0)&0xff, (TCPIPBUF->srcipaddr[1]>>8)&0xff,
	      HTONS(UDPBUF->destport), HTONS(UDPBUF->srcport),
	      len);
  }
  MIOS32_MIDI_SendDebugHexDump((u8 *)uip_appdata, len);
  UIP_TASK_MUTEX_MIDIOUT_GIVE;

  return 0; // no error
}

s32 UIP_TASK_UDP_ESP8266_MonitorPacket(u8 received, char* prefix, u32 ip, u16 port, u8 *payload, u32 len, u16 port_local)
{
  UIP_TASK_MUTEX_MIDIOUT_TAKE;
  if( received ) {
    DEBUG_MSG("[UDP:%s] from %d.%d.%d.%d:%d to port %d (%d bytes)\n", 
	      prefix,
	      (ip >> 0) & 0xff, (ip >> 8) & 0xff, (ip >> 16) & 0xff, (ip >> 24) & 0xff,
	      port, port_local,
	      len);
  } else {
    DEBUG_MSG("[UDP:%s] to %d.%d.%d.%d:%d from port %d (%d bytes)\n", 
	      prefix,
	      (ip >> 0) & 0xff, (ip >> 8) & 0xff, (ip >> 16) & 0xff, (ip >> 24) & 0xff,
	      port, port_local,
	      len);
  }
  MIOS32_MIDI_SendDebugHexDump((u8 *)payload, len);
  UIP_TASK_MUTEX_MIDIOUT_GIVE;

  return 0; // no error
}

/////////////////////////////////////////////////////////////////////////////
// Sets/Returns the UDP/OSC monitor level
/////////////////////////////////////////////////////////////////////////////
s32 UIP_TASK_UDP_MonitorLevelSet(u8 level)
{
  udp_monitor_level = level;
  return 0; // no error
}

s32 UIP_TASK_UDP_MonitorLevelGet(void)
{
  return udp_monitor_level;
}


/////////////////////////////////////////////////////////////////////////////
// Called by DHCP client once it got IP addresses
/////////////////////////////////////////////////////////////////////////////
void dhcpc_configured(const struct dhcpc_state *s)
{
  // set IP settings
  uip_sethostaddr(s->ipaddr);
  uip_setnetmask(s->netmask);
  uip_setdraddr(s->default_router);

  // start services
  UIP_TASK_StartServices();

  // print unused settings
  print_req |= PRINT_REQ_DHCP_LEASE;
}

#endif