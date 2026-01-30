"""
GAN FPGA PC Interface
Communicates with Basys 3 FPGA via UART
29th LSI Design Contest - Level 4
"""

import serial
import struct
import time
import numpy as np
import matplotlib.pyplot as plt
from typing import List, Tuple, Optional

# UART Protocol Commands
CMD_TRAIN = 0x01
CMD_GENERATE = 0x02
CMD_GET_D_OUTPUT = 0x03
CMD_GET_LOSS = 0x04
CMD_SET_EPOCHS = 0x05

# Response codes
RSP_ACK = 0xAA
RSP_TRAIN_DONE = 0xBB
RSP_IMAGE_DATA = 0xCC


class GANFPGAInterface:
    """Interface for communicating with GAN FPGA implementation"""

    def __init__(self, port: str = 'COM3', baudrate: int = 115200):
        self.port = port
        self.baudrate = baudrate
        self.ser: Optional[serial.Serial] = None

    def connect(self) -> bool:
        """Connect to FPGA via UART"""
        try:
            self.ser = serial.Serial(
                port=self.port,
                baudrate=self.baudrate,
                bytesize=serial.EIGHTBITS,
                parity=serial.PARITY_NONE,
                stopbits=serial.STOPBITS_ONE,
                timeout=1.0
            )
            print(f"Connected to {self.port} at {self.baudrate} baud")
            return True
        except serial.SerialException as e:
            print(f"Failed to connect: {e}")
            return False

    def disconnect(self):
        """Disconnect from FPGA"""
        if self.ser and self.ser.is_open:
            self.ser.close()
            print("Disconnected")

    def _send_command(self, cmd: int) -> bool:
        """Send a single-byte command"""
        if not self.ser:
            return False
        self.ser.write(bytes([cmd]))
        return True

    def _read_byte(self) -> Optional[int]:
        """Read a single byte"""
        if not self.ser:
            return None
        data = self.ser.read(1)
        return data[0] if data else None

    def _read_bytes(self, n: int) -> Optional[bytes]:
        """Read n bytes"""
        if not self.ser:
            return None
        return self.ser.read(n)

    def start_training(self, epochs: int = 100) -> bool:
        """Start training on FPGA"""
        print(f"Starting training for {epochs} epochs...")
        self._send_command(CMD_TRAIN)

        # Wait for ACK
        response = self._read_byte()
        if response == RSP_ACK:
            print("Training started")
            return True
        else:
            print(f"Unexpected response: {response}")
            return False

    def wait_training_complete(self, timeout: float = 60.0) -> bool:
        """Wait for training to complete"""
        print("Waiting for training to complete...")
        self.ser.timeout = timeout

        response = self._read_byte()
        if response == RSP_TRAIN_DONE:
            print("Training complete!")
            return True
        else:
            print(f"Training may have timed out or failed: {response}")
            return False

    def generate_image(self) -> Optional[np.ndarray]:
        """Generate an image using the trained GAN"""
        print("Generating image...")
        self._send_command(CMD_GENERATE)

        # Wait for ACK
        response = self._read_byte()
        if response != RSP_ACK:
            print(f"Unexpected response: {response}")
            return None

        # Wait for image data
        response = self._read_byte()
        if response != RSP_IMAGE_DATA:
            print(f"Expected image data header, got: {response}")
            return None

        # Read 18 bytes (9 pixels * 2 bytes each, Q8.8 format)
        data = self._read_bytes(18)
        if not data or len(data) != 18:
            print("Failed to read image data")
            return None

        # Convert from Q8.8 to float
        image = np.zeros(9)
        for i in range(9):
            # Big-endian 16-bit signed
            val = struct.unpack('>h', data[i*2:i*2+2])[0]
            image[i] = val / 256.0  # Convert from Q8.8

        return image.reshape(3, 3)

    def get_discriminator_output(self) -> Optional[float]:
        """Get the discriminator output for the last processed image"""
        self._send_command(CMD_GET_D_OUTPUT)

        data = self._read_bytes(2)
        if not data or len(data) != 2:
            return None

        val = struct.unpack('>h', data)[0]
        return val / 256.0

    def get_loss_values(self) -> Optional[Tuple[float, float, float]]:
        """Get current loss values (d_loss_real, d_loss_fake, g_loss)"""
        self._send_command(CMD_GET_LOSS)

        data = self._read_bytes(6)
        if not data or len(data) != 6:
            return None

        d_loss_real = struct.unpack('>h', data[0:2])[0] / 256.0
        d_loss_fake = struct.unpack('>h', data[2:4])[0] / 256.0
        g_loss = struct.unpack('>h', data[4:6])[0] / 256.0

        return d_loss_real, d_loss_fake, g_loss


def visualize_image(image: np.ndarray, title: str = "Generated Image"):
    """Display a 3x3 image"""
    plt.figure(figsize=(4, 4))
    plt.imshow(image, cmap='gray', vmin=0, vmax=1)
    plt.title(title)
    plt.colorbar()
    plt.show()


def compare_images(real: np.ndarray, generated: np.ndarray):
    """Compare real and generated images side by side"""
    fig, axes = plt.subplots(1, 2, figsize=(8, 4))

    axes[0].imshow(real, cmap='gray', vmin=0, vmax=1)
    axes[0].set_title("Real Image (Target)")
    axes[0].axis('off')

    axes[1].imshow(generated, cmap='gray', vmin=0, vmax=1)
    axes[1].set_title("Generated Image")
    axes[1].axis('off')

    plt.tight_layout()
    plt.show()


def main():
    """Main demo function"""
    print("=" * 50)
    print("GAN FPGA Interface")
    print("29th LSI Design Contest - Level 4")
    print("=" * 50)

    # Target image (cross pattern)
    real_image = np.array([
        [0, 1, 0],
        [1, 1, 1],
        [0, 1, 0]
    ], dtype=float)

    # Try to connect to FPGA
    gan = GANFPGAInterface(port='COM3')

    if not gan.connect():
        print("\nRunning in simulation mode (no FPGA connected)")
        print("\nSimulating GAN training...")

        # Simulate with the Python golden model
        import sys
        sys.path.insert(0, '.')
        from gan_golden_model import SimpleGAN

        model = SimpleGAN()

        # Train for a few epochs
        print("\nTraining (100 epochs)...")
        for epoch in range(100):
            z_noise = np.random.randn(2, 1) * 0.5
            d_loss_r, d_loss_f, g_loss = model.train_step(real_image.reshape(-1, 1), z_noise)

            if epoch % 20 == 0:
                print(f"Epoch {epoch}: D_loss_real={d_loss_r:.4f}, "
                      f"D_loss_fake={d_loss_f:.4f}, G_loss={g_loss:.4f}")

        # Generate image
        print("\nGenerating image...")
        z = np.random.randn(2, 1) * 0.5
        generated = model.generator_forward(z).reshape(3, 3)

        print("\nReal image:")
        print(real_image)
        print("\nGenerated image:")
        print(np.round(generated, 2))

        # Test discriminator
        y_real = model.discriminator_forward(real_image.reshape(-1, 1))
        y_fake = model.discriminator_forward(generated.reshape(-1, 1))
        print(f"\nD(real) = {y_real:.4f}")
        print(f"D(fake) = {y_fake:.4f}")

        # Visualize
        try:
            compare_images(real_image, generated)
        except Exception as e:
            print(f"Could not display images: {e}")

    else:
        # Connected to FPGA
        print("\n--- FPGA Mode ---")

        # Start training
        if gan.start_training(epochs=100):
            if gan.wait_training_complete(timeout=30):
                # Get loss values
                losses = gan.get_loss_values()
                if losses:
                    print(f"Final losses: D_real={losses[0]:.4f}, "
                          f"D_fake={losses[1]:.4f}, G={losses[2]:.4f}")

                # Generate image
                generated = gan.generate_image()
                if generated is not None:
                    print("\nGenerated image:")
                    print(np.round(generated, 2))

                    # Get discriminator output
                    d_out = gan.get_discriminator_output()
                    if d_out:
                        print(f"D(generated) = {d_out:.4f}")

                    # Visualize
                    compare_images(real_image, generated)

        gan.disconnect()

    print("\nDone!")


if __name__ == "__main__":
    main()
