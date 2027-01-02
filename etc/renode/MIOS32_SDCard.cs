//
// Renode model of an SD card in SPI mode for the virtual prototype, see
// etc/renode/README.md. Renode compiles it when the platform is loaded.
//
// It's Renode's SD card model (SD.SDCard) with two fixes. Read timing: a real card
// sends the data start token of a read at least one byte after the R1
// response (read access time N_AC >= 1 byte, see the SD specification).
// Renode's model sends it immediately, and MIOS32_SDCARD_SendSDCCmd() clocks
// one byte after R1, which then swallows the token: the sector would be
// shifted by one byte. This model inserts the gap: if the token follows R1
// directly, 0xff is returned instead and all further bytes are delayed by one
// until the chip select is released.
//
// The second fix is for reading consecutive sectors (CMD18), where the card also
// listens for a command (CMD12): MIOS32 sends 0xff while a data block is received
// with DMA, but the virtual DMA sends the previous content of the receive
// buffer. Therefore the bytes received by the card during a data block are ignored.
//
// Usage in a platform description (bin/renode_lib.sh does this):
//   sdCard: SD.MIOS32_SDCard @ spi1mux 0
//       imageFile: "<image>"
//       capacity: <size of the image in bytes>
// The image isn't changed (Renode works on a copy).
//
using System;
using Antmicro.Renode.Peripherals.SPI;

namespace Antmicro.Renode.Peripherals.SD
{
    public class MIOS32_SDCard : ISPIPeripheral, IDisposable
    {
        public MIOS32_SDCard(string imageFile, long capacity)
        {
            card = new SDCard(imageFile, capacity, persistent: false, spiMode: true);
            Reset();
        }

        public void Reset()
        {
            card.Reset();
            delayed = false;
            lastResponse = 0xff;
            blockBytes = 0;
        }

        public byte Transmit(byte data)
        {
            if(blockBytes > 0)
            {
                --blockBytes;
                return Exchange(0xff);
            }
            var result = Exchange(data);
            if(result == StartToken)
            {
                blockBytes = BlockLength;
            }
            return result;
        }

        private byte Exchange(byte data)
        {
            var response = card.Transmit(data);
            if(delayed)
            {
                var previous = lastResponse;
                lastResponse = response;
                return previous;
            }
            if(response == StartToken && lastResponse != 0xff)
            {
                // token directly after R1: insert the N_AC gap
                delayed = true;
                lastResponse = response;
                return 0xff;
            }
            lastResponse = response;
            return response;
        }

        public void FinishTransmission()
        {
            card.FinishTransmission();
            delayed = false;
            lastResponse = 0xff;
            blockBytes = 0;
        }

        public void Dispose()
        {
            card.Dispose();
        }

        private const byte StartToken = 0xfe;
        private const int BlockLength = 512 + 2; // data and CRC
        private readonly SDCard card;
        private bool delayed;
        private byte lastResponse;
        private int blockBytes;
    }
}
