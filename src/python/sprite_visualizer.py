"""
8x8 Sprite GAN - PC Visualization via UART
Receives generated sprites from FPGA and displays them.
Target: 29th LSI Design Contest

Protocol:
  0xAA                  - Start of frame header
  [HI][LO] x 64        - 64 pixel values (Q8.8 signed, big-endian)
  0x55                  - End of frame footer

Usage:
  python sprite_visualizer.py            # Auto-detect COM port
  python sprite_visualizer.py COM3       # Specify port
  python sprite_visualizer.py --demo     # Demo mode (no FPGA)
"""

import sys
import struct
import time

# Try to import optional dependencies
try:
    import serial
    HAS_SERIAL = True
except ImportError:
    HAS_SERIAL = False

try:
    import matplotlib
    matplotlib.use('TkAgg')
    import matplotlib.pyplot as plt
    import matplotlib.colors as mcolors
    HAS_MATPLOTLIB = True
except ImportError:
    HAS_MATPLOTLIB = False

import numpy as np

# =============================================================================
# CONFIGURATION
# =============================================================================
IMG_SIZE = 8
IMG_PIXELS = 64
FRAC_BITS = 8
SCALE = 256
BAUD_RATE = 115200
HEADER = 0xAA
FOOTER = 0x55

# =============================================================================
# UART RECEIVER
# =============================================================================
class SpriteReceiver:
    def __init__(self, port='COM3', baud=BAUD_RATE):
        if not HAS_SERIAL:
            raise ImportError("pyserial not installed. Run: pip install pyserial")
        self.ser = serial.Serial(port, baud, timeout=2)
        print(f"Connected to {port} at {baud} baud")

    def receive_sprite(self):
        """Wait for and receive one sprite frame from FPGA."""
        # Wait for header
        while True:
            byte = self.ser.read(1)
            if len(byte) == 0:
                continue
            if byte[0] == HEADER:
                break

        # Read 128 bytes (64 pixels * 2 bytes each)
        data = self.ser.read(IMG_PIXELS * 2)
        if len(data) != IMG_PIXELS * 2:
            print(f"Warning: Expected {IMG_PIXELS * 2} bytes, got {len(data)}")
            return None

        # Read footer
        footer = self.ser.read(1)
        if len(footer) == 0 or footer[0] != FOOTER:
            print("Warning: Missing or incorrect footer")

        # Parse Q8.8 values (big-endian signed)
        pixels = np.zeros(IMG_PIXELS)
        for i in range(IMG_PIXELS):
            hi = data[i * 2]
            lo = data[i * 2 + 1]
            val = (hi << 8) | lo
            # Convert to signed
            if val & 0x8000:
                val -= 0x10000
            pixels[i] = val / SCALE

        return pixels.reshape(IMG_SIZE, IMG_SIZE)

    def close(self):
        self.ser.close()

# =============================================================================
# VISUALIZATION
# =============================================================================
def print_ascii_sprite(img, title=""):
    """Print sprite as ASCII art."""
    if title:
        print(f"\n{title}:")
    print("+" + "-" * (IMG_SIZE * 2) + "+")
    for row in range(IMG_SIZE):
        line = "|"
        for col in range(IMG_SIZE):
            line += "##" if img[row, col] > 0.5 else ".."
        line += "|"
        print(line)
    print("+" + "-" * (IMG_SIZE * 2) + "+")

def show_matplotlib_sprite(img, title="Generated Sprite", ax=None):
    """Display sprite using matplotlib."""
    if not HAS_MATPLOTLIB:
        print("matplotlib not available, showing ASCII only")
        print_ascii_sprite(img, title)
        return

    if ax is None:
        fig, ax = plt.subplots(1, 1, figsize=(6, 6))

    # Binary thresholded view
    binary = (img > 0.5).astype(float)

    # Custom colormap: dark background, bright pixels
    cmap = mcolors.ListedColormap(['#1a1a2e', '#00ff88'])
    ax.imshow(binary, cmap=cmap, interpolation='nearest',
              vmin=0, vmax=1)

    # Grid lines
    for i in range(IMG_SIZE + 1):
        ax.axhline(i - 0.5, color='#333355', linewidth=0.5)
        ax.axvline(i - 0.5, color='#333355', linewidth=0.5)

    ax.set_title(title, fontsize=14, color='white', pad=10)
    ax.set_xticks([])
    ax.set_yticks([])
    ax.set_facecolor('#1a1a2e')

    return ax

def live_display(receiver):
    """Live updating display of sprites from FPGA."""
    if not HAS_MATPLOTLIB:
        # Fallback to ASCII mode
        print("Live mode (ASCII)  -- Press Ctrl+C to exit")
        sprite_count = 0
        try:
            while True:
                img = receiver.receive_sprite()
                if img is not None:
                    sprite_count += 1
                    print_ascii_sprite(img, f"Sprite #{sprite_count}")
        except KeyboardInterrupt:
            print(f"\nReceived {sprite_count} sprites")
        return

    # Matplotlib live mode
    plt.style.use('dark_background')
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 6))
    fig.suptitle('8x8 Sprite GAN - FPGA Output', fontsize=16, color='#00ff88')
    plt.ion()
    plt.show()

    sprite_count = 0
    try:
        while True:
            img = receiver.receive_sprite()
            if img is not None:
                sprite_count += 1

                ax1.clear()
                ax2.clear()

                # Binary view
                show_matplotlib_sprite(img, f"Sprite #{sprite_count} (Binary)", ax1)

                # Heatmap view (raw values)
                im = ax2.imshow(img, cmap='hot', interpolation='nearest',
                               vmin=0, vmax=1)
                ax2.set_title(f"Sprite #{sprite_count} (Confidence)", fontsize=14,
                            color='white', pad=10)
                ax2.set_xticks([])
                ax2.set_yticks([])

                # Grid
                for i in range(IMG_SIZE + 1):
                    ax2.axhline(i - 0.5, color='gray', linewidth=0.5, alpha=0.3)
                    ax2.axvline(i - 0.5, color='gray', linewidth=0.5, alpha=0.3)

                fig.canvas.draw()
                fig.canvas.flush_events()

                print_ascii_sprite(img, f"Sprite #{sprite_count}")

    except KeyboardInterrupt:
        print(f"\nReceived {sprite_count} sprites")
    finally:
        plt.ioff()

# =============================================================================
# DEMO MODE (no FPGA)
# =============================================================================
def demo_mode():
    """Run demo without FPGA using the golden model."""
    print("=== DEMO MODE (no FPGA) ===\n")

    # Import golden model
    sys.path.insert(0, '.')
    try:
        from gan_sprite_golden import SpriteGAN, get_sprite_data, Config
    except ImportError:
        print("Cannot import golden model. Run from src/python/ directory.")
        return

    sprites = get_sprite_data()
    sprite_names = list(sprites.keys())

    # Train on a sprite
    print("Training on 'heart' sprite...")
    gan = SpriteGAN(seed=42)
    gan.train(sprites['heart'], epochs=2001, print_every=500)

    # Generate and display
    if HAS_MATPLOTLIB:
        plt.style.use('dark_background')
        fig, axes = plt.subplots(2, 4, figsize=(16, 8))
        fig.suptitle('8x8 Sprite GAN - Generated Pixel Art', fontsize=18, color='#00ff88')

        # Show 8 different latent vectors
        for idx in range(8):
            z = np.random.randn(Config.G_INPUT, 1) * 0.5
            gen = gan.generator_forward(z)
            img = gen.reshape(IMG_SIZE, IMG_SIZE)

            row, col = idx // 4, idx % 4
            show_matplotlib_sprite(img, f"z={z.flatten()[:2].round(2)}", axes[row, col])
            print_ascii_sprite(img, f"Variant {idx+1}")

        plt.tight_layout()
        plt.savefig('sprite_gan_output.png', dpi=150, bbox_inches='tight',
                    facecolor='#1a1a2e')
        print("\nSaved to sprite_gan_output.png")
        plt.show()
    else:
        # ASCII only
        for idx in range(4):
            z = np.random.randn(Config.G_INPUT, 1) * 0.5
            gen = gan.generator_forward(z)
            img = gen.reshape(IMG_SIZE, IMG_SIZE)
            print_ascii_sprite(img, f"Variant {idx+1}")

# =============================================================================
# MAIN
# =============================================================================
if __name__ == "__main__":
    if '--demo' in sys.argv:
        demo_mode()
    elif '--help' in sys.argv or '-h' in sys.argv:
        print(__doc__)
    else:
        port = sys.argv[1] if len(sys.argv) > 1 else 'COM3'
        try:
            receiver = SpriteReceiver(port)
            live_display(receiver)
            receiver.close()
        except Exception as e:
            print(f"Could not connect to FPGA on {port}: {e}")
            print("Running in demo mode instead...\n")
            demo_mode()
