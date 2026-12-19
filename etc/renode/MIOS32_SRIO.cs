//
// Renode model of a MIOS32 SRIO chain (74HC165 DIN and 74HC595 DOUT shift
// registers at J8/J9 of the core module) for the virtual prototype, see
// etc/renode/README.md. Renode compiles it when the platform is loaded.
//
// The bytes are indexed like the arrays of mios32_srio.c: the n-th byte of a
// scan is mios32_srio_dout[n] (sent by the core) and mios32_srio_din[n]
// (received). The RC latch pin (connected to OnGPIO) starts a new scan.
//
// Monitor commands (the model is sysbus.spi2.srio, see MBHP_CORE_STM32F4.repl).
// <pin> is the MIOS32 pin number as used by MIOS32_DIN_PinGet() and
// MIOS32_DOUT_PinSet(): (<SR number>-1)*8 + <pin of the SR>
//   sysbus.spi2.srio Press <pin>          button at DIN <pin> pressed (low active)
//   sysbus.spi2.srio Release <pin>        button at DIN <pin> released
//   sysbus.spi2.srio DoutPin <pin>        value of DOUT <pin> (0/1) of the last scan
//   sysbus.spi2.srio SetDin <n> <value>   mios32_srio_din[<n>], 0xff = no button pressed
//   sysbus.spi2.srio GetDout <n>          mios32_srio_dout[<n>] of the last scan
//   sysbus.spi2.srio Scans                number of completed scans
//   sysbus.spi2.srio ScanLength           number of bytes of the last scan
//
using System;
using Antmicro.Renode.Core;
using Antmicro.Renode.Logging;
using Antmicro.Renode.Peripherals.SPI;

namespace Antmicro.Renode.Peripherals.SPI
{
    public class MIOS32_SRIO : ISPIPeripheral, IGPIOReceiver
    {
        public MIOS32_SRIO(int chainLength = 32)
        {
            din = new byte[chainLength];
            dout = new byte[chainLength];
            shifted = new byte[chainLength];
            Reset();
        }

        public void Reset()
        {
            for(var i = 0; i < din.Length; ++i)
            {
                din[i] = 0xff;
                dout[i] = 0x00;
                shifted[i] = 0x00;
            }
            position = 0;
            scanLength = 0;
            scans = 0;
            latch = true;
        }

        public byte Transmit(byte data)
        {
            if(position >= din.Length)
            {
                return 0xff; // longer than the chain: nothing connected
            }
            shifted[position] = data;
            return din[position++];
        }

        public void FinishTransmission()
        {
        }

        // RC pin: a rising edge latches the DOUT values and starts a new scan
        public void OnGPIO(int number, bool value)
        {
            if(value && !latch && position > 0)
            {
                Array.Copy(shifted, dout, position);
                scanLength = position;
                position = 0;
                ++scans;
            }
            else if(value && !latch)
            {
                position = 0;
            }
            latch = value;
        }

        public void SetDin(int sr, int value)
        {
            din[sr] = (byte)value;
        }

        public void Press(int pin)
        {
            din[pin >> 3] &= (byte)~(1 << (pin & 7));
        }

        public void Release(int pin)
        {
            din[pin >> 3] |= (byte)(1 << (pin & 7));
        }

        // like MIOS32_DOUT_PinSet(): the first byte of a scan is shifted into
        // the last SR of the chain, MSB first
        public int DoutPin(int pin)
        {
            var n = scanLength - (pin >> 3) - 1;
            if(n < 0)
            {
                return -1; // not scanned
            }
            return (dout[n] >> ((pin & 7) ^ 7)) & 1;
        }

        public int GetDout(int sr)
        {
            return dout[sr];
        }

        public int Scans()
        {
            return scans;
        }

        public int ScanLength()
        {
            return scanLength;
        }

        private readonly byte[] din;
        private readonly byte[] dout;
        private readonly byte[] shifted;
        private int position;
        private int scanLength;
        private int scans;
        private bool latch;
    }
}
