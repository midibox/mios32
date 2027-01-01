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
// Button matrix (e.g. MIDIbox SEQ V4 Lite, see seq_blm8x8.c): a DOUT SR
// selects one of 8 rows (low active), a DIN SR reads the 8 columns of the
// selected row (low active = pressed). The DIN value of a scan belongs to
// the row latched at the end of the scan before, like on the hardware.
//   sysbus.spi2.srio Matrix <rowsel SR> <DIN SR>   connect the matrix
//                                         (SR numbers 1..n, as in MBSEQ_HW.V4L)
//   sysbus.spi2.srio Matrix <rowsel SR> <DIN SR> <n>   connect a further matrix,
//                                         n = 1..15 (n = 0: the first one)
//   sysbus.spi2.srio MatrixPress <button>          button <row>*8+<column> pressed
//                                         (+ n*64 for the matrix n)
//   sysbus.spi2.srio MatrixRelease <button>        button released
//
// Transfer time: Renode's SPI and DMA need no time, but on the hardware a byte
// takes 8 bits at 42 MHz / 128 = 24.4 us (0.78 ms for 32 SRs). The "scan
// finished" interrupt of the DMA (input 1) is therefore delayed by this time
// before it is passed to the CPU (IRQ). Without the delay, an application that
// restarts the scan in this interrupt (e.g. MIDIbox NG, see
// MIOS32_DONT_SERVICE_SRIO_SCAN) would only execute interrupts, never a task.
//
using System;
using Antmicro.Renode.Core;
using Antmicro.Renode.Logging;
using Antmicro.Renode.Peripherals.SPI;
using Antmicro.Renode.Time;

namespace Antmicro.Renode.Peripherals.SPI
{
    public class MIOS32_SRIO : ISPIPeripheral, IGPIOReceiver
    {
        public MIOS32_SRIO(IMachine machine, int chainLength = 32)
        {
            this.machine = machine;
            IRQ = new GPIO();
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
            for(var i = 0; i < matrix.Length; ++i)
            {
                matrix[i] = 0xff;
            }
            position = 0;
            scanLength = 0;
            scans = 0;
            latch = true;
            dmaIrq = false;
            ++dmaIrqId;
            IRQ.Unset();
        }

        public byte Transmit(byte data)
        {
            if(position >= din.Length)
            {
                return 0xff; // longer than the chain: nothing connected
            }
            shifted[position] = data;
            var value = din[position];
            for(var m = 0; m < NumMatrices; ++m)
            {
                if(matrixDinSr[m] > 0 && position == matrixDinSr[m] - 1)
                {
                    value &= MatrixColumns(m);
                }
            }
            ++position;
            return value;
        }

        // columns of the rows selected by the DOUT values of the last scan
        private byte MatrixColumns(int m)
        {
            var n = scanLength - matrixRowselSr[m];
            if(n < 0)
            {
                return 0xff; // not scanned yet
            }
            var rowsel = dout[n]; // MSB first: bit 7 is pin 0 of the SR
            byte columns = 0xff;
            for(var row = 0; row < 8; ++row)
            {
                if(((rowsel >> (row ^ 7)) & 1) == 0)
                {
                    columns &= matrix[m * 8 + row];
                }
            }
            return columns;
        }

        public void Matrix(int rowselSr, int dinSr, int n = 0)
        {
            matrixRowselSr[n] = rowselSr;
            matrixDinSr[n] = dinSr;
        }

        public void MatrixPress(int button)
        {
            matrix[button >> 3] &= (byte)~(1 << (button & 7));
        }

        public void MatrixRelease(int button)
        {
            matrix[button >> 3] |= (byte)(1 << (button & 7));
        }

        public void FinishTransmission()
        {
        }

        // interrupt of the DMA: passed on after the transfer time of the bytes
        private void OnDmaIrq(bool value)
        {
            if(value == dmaIrq)
            {
                return;
            }
            dmaIrq = value;
            var id = ++dmaIrqId; // a scheduled interrupt becomes invalid
            if(!value)
            {
                IRQ.Unset();
                return;
            }
            var time = TimeInterval.FromMicroseconds((ulong)(position * 8 * 128 / 42));
            machine.ScheduleAction(time, _ =>
            {
                if(id == dmaIrqId)
                {
                    IRQ.Set();
                }
            });
        }

        // input 0: RC pin, a rising edge latches the DOUT values and starts a new scan
        // input 1: interrupt of the DMA stream that receives the DIN values
        public void OnGPIO(int number, bool value)
        {
            if(number == 1)
            {
                OnDmaIrq(value);
                return;
            }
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

        public GPIO IRQ { get; }

        private const int NumMatrices = 16;

        private readonly IMachine machine;
        private readonly byte[] din;
        private readonly byte[] dout;
        private readonly byte[] shifted;
        private readonly byte[] matrix = new byte[NumMatrices * 8];
        private readonly int[] matrixRowselSr = new int[NumMatrices];
        private readonly int[] matrixDinSr = new int[NumMatrices];
        private int position;
        private int scanLength;
        private int scans;
        private bool latch;
        private bool dmaIrq;
        private int dmaIrqId;
    }
}
