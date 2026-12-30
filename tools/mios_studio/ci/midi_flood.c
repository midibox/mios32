// Test helper for macOS: creates a virtual MIDI IN and OUT port and sends
// SysEx messages to the MIDI IN without a break until it is stopped.
// Used by test_headless.sh to check that MIOS Studio quits without a crash
// while MIDI messages are still arriving.
//
//   clang -o midi_flood midi_flood.c -framework CoreMIDI -framework CoreFoundation
//   midi_flood <port name> <max. seconds>

#include <CoreMIDI/CoreMIDI.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

// messages sent to the virtual MIDI OUT are ignored
static void notifyReceive(const MIDIPacketList *list, void *ref, void *src)
{
}

int main(int argc, char **argv)
{
    if( argc != 3 ) {
        fprintf(stderr, "SYNTAX: midi_flood <port name> <max. seconds>\n");
        return 1;
    }

    CFStringRef name = CFStringCreateWithCString(NULL, argv[1], kCFStringEncodingUTF8);
    MIDIClientRef client;
    MIDIEndpointRef source, destination;
    if( MIDIClientCreate(name, NULL, NULL, &client) != noErr ||
        MIDISourceCreate(client, name, &source) != noErr ||
        MIDIDestinationCreate(client, name, notifyReceive, NULL, &destination) != noErr ) {
        fprintf(stderr, "ERROR: can't create the virtual MIDI ports\n");
        return 1;
    }

    printf("ready\n");
    fflush(stdout);

    // a SysEx message that no component of MIOS Studio reacts on
    const Byte sysex[] = { 0xf0, 0x7d, 0x01, 0x02, 0x03, 0x04, 0xf7 };
    Byte buffer[256];
    MIDIPacketList *list = (MIDIPacketList *)buffer;
    time_t end = time(NULL) + atoi(argv[2]);

    while( time(NULL) < end ) {
        MIDIPacket *packet = MIDIPacketListInit(list);
        MIDIPacketListAdd(list, sizeof(buffer), packet, 0, sizeof(sysex), sysex);
        MIDIReceived(source, list);
        usleep(300);
    }

    return 0;
}
