"""
Audio Synthesizer GAN - PC Visualizer & Player
Receives generated waveforms from FPGA via UART and plays them.
Target: 29th LSI Design Contest

Protocol (same as sprite):
  0xAA                  - Start of frame header
  [HI][LO] x 64        - 64 sample values (Q8.8 signed, big-endian)
  0x55                  - End of frame footer

Usage:
  python audio_visualizer.py            # Auto-detect COM port
  python audio_visualizer.py COM3       # Specify port
  python audio_visualizer.py --demo     # Demo mode (no FPGA)
"""

import sys
import struct
import time
import numpy as np

N_SAMPLES = 64
FRAC_BITS = 8
SCALE = 2 ** FRAC_BITS
BAUD_RATE = 115200

SOUND_NAMES = ['sine', 'sawtooth', 'square', 'triangle', 'kick', 'snare', 'bass', 'pluck']

def print_waveform_ascii(samples, width=64, height=16):
    """Print waveform as ASCII art."""
    grid = [[' ' for _ in range(width)] for _ in range(height)]

    for i, s in enumerate(samples[:width]):
        row = int((1.0 - np.clip(s, 0, 1)) * (height - 1))
        col = i
        if 0 <= row < height:
            grid[row][col] = '#'

    print("1.0 |" + "-" * width + "|")
    for r, row in enumerate(grid):
        label = "    |" if r != height // 2 else "0.5 |"
        print(label + "".join(row) + "|")
    print("0.0 |" + "-" * width + "|")

def parse_frame(raw_bytes):
    """Parse UART frame into float samples."""
    samples = []
    for i in range(0, len(raw_bytes), 2):
        hi = raw_bytes[i]
        lo = raw_bytes[i + 1]
        val = (hi << 8) | lo
        if val & 0x8000:
            val -= 0x10000
        samples.append(val / SCALE)
    return np.array(samples)

def play_audio(samples, sample_rate=16000, loops=3):
    """Play waveform through speakers using sounddevice if available."""
    try:
        import sounddevice as sd
        # Tile the 64-sample waveform to make it audible
        wave = np.tile(samples, sample_rate // len(samples) * loops)
        # Normalize to [-1, 1] for audio output
        wave_audio = 2.0 * wave - 1.0
        # Apply fade in/out to avoid clicks
        fade_len = min(500, len(wave_audio) // 4)
        wave_audio[:fade_len] *= np.linspace(0, 1, fade_len)
        wave_audio[-fade_len:] *= np.linspace(1, 0, fade_len)
        sd.play(wave_audio.astype(np.float32), sample_rate)
        sd.wait()
    except ImportError:
        print("  (Install 'sounddevice' for audio playback: pip install sounddevice)")
    except Exception as e:
        print(f"  Audio playback error: {e}")

def demo_mode():
    """Demo mode: generate and display waveforms without FPGA."""
    print("=" * 64)
    print("AUDIO SYNTH GAN - DEMO MODE (no FPGA)")
    print("=" * 64)

    # Import golden model for demo
    try:
        sys.path.insert(0, '.')
        from audio_gan_golden import get_waveform_data
        waveforms = get_waveform_data()
    except ImportError:
        # Generate basic waveforms directly
        n = np.arange(N_SAMPLES) / N_SAMPLES
        waveforms = {
            'sine':     0.5 + 0.5 * np.sin(2 * np.pi * n),
            'sawtooth': n.copy(),
            'square':   (n < 0.5).astype(float),
            'triangle': np.where(n < 0.5, 2 * n, 2 * (1 - n)),
        }

    for name, wave in waveforms.items():
        print(f"\n--- {name.upper()} ---")
        print_waveform_ascii(wave)

        stats = f"  min={wave.min():.3f}  max={wave.max():.3f}  mean={wave.mean():.3f}"
        print(stats)

        play_audio(wave)
        time.sleep(0.5)

def uart_mode(port):
    """Receive waveforms from FPGA via UART."""
    try:
        import serial
    except ImportError:
        print("Error: pyserial required. Install with: pip install pyserial")
        return

    print(f"Connecting to {port} at {BAUD_RATE} baud...")
    ser = serial.Serial(port, BAUD_RATE, timeout=2)
    print("Connected. Waiting for waveforms...\n")

    frame_count = 0
    while True:
        # Wait for header byte 0xAA
        b = ser.read(1)
        if len(b) == 0:
            continue
        if b[0] != 0xAA:
            continue

        # Read 128 bytes (64 samples x 2 bytes)
        data = ser.read(N_SAMPLES * 2)
        if len(data) != N_SAMPLES * 2:
            print(f"  Incomplete frame ({len(data)} bytes)")
            continue

        # Read footer byte 0x55
        footer = ser.read(1)
        if len(footer) == 0 or footer[0] != 0x55:
            print("  Bad footer")
            continue

        # Parse and display
        samples = parse_frame(data)
        frame_count += 1

        print(f"\nFrame {frame_count}:")
        print_waveform_ascii(samples)
        stats = f"  min={samples.min():.3f}  max={samples.max():.3f}  mean={samples.mean():.3f}"
        print(stats)

        play_audio(samples)

# =============================================================================
# MAIN
# =============================================================================
if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--demo":
        demo_mode()
    elif len(sys.argv) > 1:
        uart_mode(sys.argv[1])
    else:
        # Try auto-detect
        try:
            import serial.tools.list_ports
            ports = list(serial.tools.list_ports.comports())
            if ports:
                port = ports[0].device
                print(f"Auto-detected: {port}")
                uart_mode(port)
            else:
                print("No COM ports found. Running demo mode.")
                demo_mode()
        except ImportError:
            print("No serial port specified. Running demo mode.")
            demo_mode()
