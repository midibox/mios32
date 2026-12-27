#!/usr/bin/env python3
"""Sends and receives OSC test messages (UDP). Python 3, no extra packages.

  osc_test.py send <host> <port> <path> [<argument> ...]
  osc_test.py listen <port> [--seconds <n>]

Arguments: i:<integer>  f:<float>  s:<string>  m:<MIDI bytes, hex>
  osc_test.py send 192.168.10.2 8000 /test
  osc_test.py send 192.168.10.2 8000 /1/note i:60 i:100
  osc_test.py send 192.168.10.2 8000 /midi1 m:903c64
"""
import argparse
import socket
import struct
import sys
import time


def pad(data):
    """OSC strings are zero terminated and filled up to a multiple of 4."""
    return data + b"\0" * (4 - len(data) % 4)


def encode(path, args):
    if not path.startswith("/"):
        raise ValueError("the path must start with '/'")
    types, data = ",", b""
    for arg in args:
        kind, sep, value = arg.partition(":")
        if not sep or kind not in ("i", "f", "s", "m"):
            raise ValueError("wrong argument '%s', expected i:, f:, s: or m:" % arg)
        types += kind
        if kind == "i":
            data += struct.pack(">i", int(value, 0))
        elif kind == "f":
            data += struct.pack(">f", float(value))
        elif kind == "s":
            data += pad(value.encode())
        else:
            midi = bytes.fromhex(value)
            if not 1 <= len(midi) <= 3:
                raise ValueError("m: expects 1 to 3 MIDI bytes, e.g. m:903c64")
            data += b"\0" + midi + b"\0" * (3 - len(midi))  # port id, status, data1, data2
    return pad(path.encode()) + pad(types.encode()) + data


def get_string(data, pos):
    end = data.index(b"\0", pos)
    return data[pos:end].decode("latin-1"), pos + (end - pos) // 4 * 4 + 4


def decode(data):
    """Returns the messages of a packet as text lines."""
    if data.startswith(b"#bundle\0"):
        lines, pos = [], 16
        while pos + 4 <= len(data):
            size = struct.unpack_from(">i", data, pos)[0]
            if size <= 0 or pos + 4 + size > len(data):
                raise ValueError("invalid bundle")
            lines += decode(data[pos + 4:pos + 4 + size])
            pos += 4 + size
        return lines
    path, pos = get_string(data, 0)
    if not path.startswith("/"):
        raise ValueError("no OSC path")
    if pos >= len(data):
        return [path]
    types, pos = get_string(data, pos)
    out = [path, types]
    for kind in types[1:]:
        if kind == "i":
            out.append(str(struct.unpack_from(">i", data, pos)[0]))
            pos += 4
        elif kind == "f":
            out.append("%.3f" % struct.unpack_from(">f", data, pos)[0])
            pos += 4
        elif kind == "m":
            out.append("[%s]" % struct.unpack_from("4s", data, pos)[0].hex(" "))
            pos += 4
        elif kind in "sS":
            text, pos = get_string(data, pos)
            out.append('"%s"' % text)
        elif kind == "b":
            size = struct.unpack_from(">i", data, pos)[0]
            if size < 0 or pos + 4 + size > len(data):
                raise ValueError("invalid blob")
            out.append("<%s>" % data[pos + 4:pos + 4 + size].hex(" "))
            pos += 4 + (size + 3) // 4 * 4
        elif kind not in "TFNI":
            out.append("(type '%s' not supported)" % kind)
            break
    return [" ".join(out)]


def send(opts):
    packet = encode(opts.path, opts.args)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.connect((opts.host, opts.port))
        sock.send(packet)
        print("sent from %s:%d to %s:%d: %s" % (sock.getsockname() + (opts.host, opts.port, decode(packet)[0])))
    print("(UDP has no confirmation: check the UDP monitor of the MIDIbox)")


def listen(opts):
    count = 0
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("", opts.port))
        print("listening on UDP port %d for %g seconds" % (opts.port, opts.seconds), flush=True)
        end = time.monotonic() + opts.seconds
        while True:
            left = end - time.monotonic()
            if left <= 0:
                break
            sock.settimeout(left)
            try:
                data, sender = sock.recvfrom(65535)
            except socket.timeout:
                break
            count += 1
            try:
                lines = decode(data)
            except (ValueError, struct.error) as error:
                lines = ["no valid OSC message (%s): %s" % (error, data.hex(" "))]
            for line in lines:
                print("%s:%d  %s" % (sender[0], sender[1], line), flush=True)
    print("%d packet(s) received" % count)
    return 0 if count else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    cmd = sub.add_parser("send", help="send one message")
    cmd.add_argument("host")
    cmd.add_argument("port", type=int)
    cmd.add_argument("path")
    cmd.add_argument("args", nargs="*")
    cmd.set_defaults(run=send)
    cmd = sub.add_parser("listen", help="print received messages; exit code 1 if there were none")
    cmd.add_argument("port", type=int)
    cmd.add_argument("--seconds", type=float, default=20)
    cmd.set_defaults(run=listen)
    opts = parser.parse_args()
    try:
        return opts.run(opts) or 0
    except KeyboardInterrupt:
        return 130
    except (OSError, ValueError, OverflowError) as error:
        print("ERROR: %s" % error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
