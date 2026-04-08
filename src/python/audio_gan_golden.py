"""
Audio Synthesizer GAN - Golden Model
Target: 29th LSI Design Contest (Level 4 - Advanced)
Board: Basys 3 (Artix-7)

Architecture (same as Sprite GAN - demonstrates GAN universality):
  Generator:     4 inputs -> 16 hidden (ReLU) -> 64 outputs (Sigmoid)
  Discriminator: 64 inputs -> 16 hidden (ReLU) -> 1 output (Sigmoid)

Each output = one audio sample (64 samples per waveform period).
8 sound banks: sine, sawtooth, square, triangle, kick, snare, bass, pluck.

Fixed-point: Q8.8 (16-bit signed, 8 fractional bits)
PWM DAC output at ~16kHz sample rate -> ~250Hz fundamental.
"""

import numpy as np
import os
np.set_printoptions(precision=4, suppress=True, linewidth=120)

# =============================================================================
# CONFIGURATION (matches sprite GAN exactly)
# =============================================================================
class Config:
    N_SAMPLES = 64          # Samples per waveform (was IMG_PIXELS)
    D_HIDDEN = 16           # Discriminator hidden units
    G_INPUT = 4             # Generator input (latent space)
    G_HIDDEN = 16           # Generator hidden units
    LEARNING_RATE = 0.01
    EPSILON = 1e-15
    FRAC_BITS = 8           # Q8.8 format
    SCALE = 256             # 2^8

# =============================================================================
# AUDIO WAVEFORM TRAINING DATA
# =============================================================================
def get_waveform_data():
    """Define 64-sample waveform targets normalized to [0, 1]."""
    n = np.arange(Config.N_SAMPLES) / Config.N_SAMPLES
    waveforms = {}

    # Sine wave (one full period)
    waveforms['sine'] = 0.5 + 0.5 * np.sin(2 * np.pi * n)

    # Sawtooth (rising ramp)
    waveforms['sawtooth'] = n.copy()

    # Square wave (50% duty cycle)
    waveforms['square'] = (n < 0.5).astype(float)

    # Triangle wave
    waveforms['triangle'] = np.where(n < 0.5, 2 * n, 2 * (1 - n))

    # Kick drum (decaying low-freq sine)
    decay = np.exp(-4 * n)
    waveforms['kick'] = 0.5 + 0.5 * np.sin(2 * np.pi * 2 * n) * decay

    # Snare (noise burst with fast decay)
    rng = np.random.RandomState(123)
    noise = rng.rand(Config.N_SAMPLES)
    envelope = np.exp(-6 * n)
    waveforms['snare'] = noise * envelope

    # Bass (sine + 2nd harmonic)
    waveforms['bass'] = 0.5 + 0.3 * np.sin(2 * np.pi * n) + 0.2 * np.sin(4 * np.pi * n)

    # Pluck (damped high-freq sine)
    pluck_decay = np.exp(-5 * n)
    waveforms['pluck'] = 0.5 + 0.5 * np.sin(2 * np.pi * 4 * n) * pluck_decay

    # Clamp all to [0, 1]
    for k in waveforms:
        waveforms[k] = np.clip(waveforms[k], 0.0, 1.0)

    return waveforms

# =============================================================================
# ACTIVATION FUNCTIONS
# =============================================================================
def relu(z):
    return np.maximum(0, z)

def relu_derivative(z):
    return (z > 0).astype(float)

def sigmoid(z):
    z = np.clip(z, -500, 500)
    return 1.0 / (1.0 + np.exp(-z))

def sigmoid_derivative(y):
    return y * (1 - y)

# =============================================================================
# AUDIO GAN CLASS (identical architecture to SpriteGAN)
# =============================================================================
class AudioGAN:
    def __init__(self, seed=42):
        rng = np.random.RandomState(seed)
        g_scale2 = np.sqrt(2.0 / Config.G_INPUT)
        g_scale3 = np.sqrt(2.0 / Config.G_HIDDEN)
        d_scale2 = np.sqrt(2.0 / Config.N_SAMPLES)
        d_scale3 = np.sqrt(2.0 / Config.D_HIDDEN)

        self.W_g2 = rng.randn(Config.G_HIDDEN, Config.G_INPUT) * g_scale2
        self.W_g3 = rng.randn(Config.N_SAMPLES, Config.G_HIDDEN) * g_scale3
        self.b_g2 = np.zeros((Config.G_HIDDEN, 1))
        self.b_g3 = np.zeros((Config.N_SAMPLES, 1))

        self.W_d2 = rng.randn(Config.D_HIDDEN, Config.N_SAMPLES) * d_scale2
        self.W_d3 = rng.randn(1, Config.D_HIDDEN) * d_scale3
        self.b_d2 = np.zeros((Config.D_HIDDEN, 1))
        self.b_d3 = np.zeros((1, 1))

        self.cache = {}

    def generator_forward(self, z):
        z = z.reshape(-1, 1)
        z_g2 = self.W_g2 @ z + self.b_g2
        a_g2 = relu(z_g2)
        z_g3 = self.W_g3 @ a_g2 + self.b_g3
        x_fake = sigmoid(z_g3)
        self.cache.update({'g_z': z, 'g_z2': z_g2, 'g_a2': a_g2, 'g_z3': z_g3, 'g_x': x_fake})
        return x_fake

    def discriminator_forward(self, x):
        x = x.reshape(-1, 1)
        z_d2 = self.W_d2 @ x + self.b_d2
        a_d2 = relu(z_d2)
        z_d3 = self.W_d3 @ a_d2 + self.b_d3
        y = sigmoid(z_d3)
        self.cache.update({'d_x': x, 'd_z2': z_d2, 'd_a2': a_d2, 'd_z3': z_d3, 'd_y': y})
        return y[0, 0]

    def bce_loss(self, y_pred, y_true):
        y_pred = np.clip(y_pred, Config.EPSILON, 1 - Config.EPSILON)
        return -y_true * np.log(y_pred) - (1 - y_true) * np.log(1 - y_pred)

    def discriminator_backward(self, y_pred, y_true):
        dz3 = np.array([[y_pred - y_true]])
        dW_d3 = dz3 * self.cache['d_a2'].T
        db_d3 = dz3
        da2 = self.W_d3.T @ dz3
        dz2 = da2 * relu_derivative(self.cache['d_z2'])
        dW_d2 = dz2 @ self.cache['d_x'].T
        db_d2 = dz2
        return dW_d2, db_d2, dW_d3, db_d3

    def generator_backward(self, d_loss_dx):
        dx = d_loss_dx.reshape(-1, 1)
        dz3 = dx * sigmoid_derivative(self.cache['g_x'])
        dW_g3 = dz3 @ self.cache['g_a2'].T
        db_g3 = dz3
        da2 = self.W_g3.T @ dz3
        dz2 = da2 * relu_derivative(self.cache['g_z2'])
        dW_g2 = dz2 @ self.cache['g_z'].T
        db_g2 = dz2
        return dW_g2, db_g2, dW_g3, db_g3

    def train_step(self, x_real, z_noise, lr=Config.LEARNING_RATE):
        # Train D on real
        y_real = self.discriminator_forward(x_real)
        d_loss_real = self.bce_loss(y_real, 1.0)
        dW_d2_r, db_d2_r, dW_d3_r, db_d3_r = self.discriminator_backward(y_real, 1.0)

        # Train D on fake
        x_fake = self.generator_forward(z_noise)
        y_fake = self.discriminator_forward(x_fake)
        d_loss_fake = self.bce_loss(y_fake, 0.0)
        dW_d2_f, db_d2_f, dW_d3_f, db_d3_f = self.discriminator_backward(y_fake, 0.0)

        # Update D (batch averaged)
        self.W_d2 -= lr * (dW_d2_r + dW_d2_f) / 2
        self.b_d2 -= lr * (db_d2_r + db_d2_f) / 2
        self.W_d3 -= lr * (dW_d3_r + dW_d3_f) / 2
        self.b_d3 -= lr * (db_d3_r + db_d3_f) / 2

        # Train G
        x_fake = self.generator_forward(z_noise)
        y_fake = self.discriminator_forward(x_fake)
        g_loss = self.bce_loss(y_fake, 1.0)

        dz3 = np.array([[y_fake - 1.0]])
        da2 = self.W_d3.T @ dz3
        dz2 = da2 * relu_derivative(self.cache['d_z2'])
        dx_fake = self.W_d2.T @ dz2

        dW_g2, db_g2, dW_g3, db_g3 = self.generator_backward(dx_fake)
        self.W_g2 -= lr * dW_g2
        self.b_g2 -= lr * db_g2
        self.W_g3 -= lr * dW_g3
        self.b_g3 -= lr * db_g3

        return d_loss_real, d_loss_fake, g_loss

    def train(self, x_real, epochs=2000, print_every=500):
        x_real_flat = x_real.flatten().reshape(-1, 1)
        for epoch in range(epochs):
            z_noise = np.random.randn(Config.G_INPUT, 1) * 0.5
            d_lr, d_lf, g_l = self.train_step(x_real_flat, z_noise)
            if epoch % print_every == 0:
                z_test = np.array([[0.5], [-0.3], [0.7], [-0.1]])
                gen = self.generator_forward(z_test).flatten()
                mse = np.mean((gen - x_real.flatten())**2)
                print(f"  Epoch {epoch:5d} | D_real={d_lr:.4f} D_fake={d_lf:.4f} G={g_l:.4f} | MSE={mse:.6f}")

# =============================================================================
# VISUALIZATION
# =============================================================================
def print_waveform(samples, title="", width=64):
    """Print waveform as ASCII art."""
    if title:
        print(f"\n{title}:")
    height = 8
    grid = [['.' for _ in range(width)] for _ in range(height)]

    for i, s in enumerate(samples[:width]):
        row = int((1.0 - np.clip(s, 0, 1)) * (height - 1))
        col = i
        grid[row][col] = '#'

    print("1.0 " + "-" * width)
    for row in grid:
        print("    " + "".join(row))
    print("0.0 " + "-" * width)

# =============================================================================
# WEIGHT EXPORT (same format as sprite GAN)
# =============================================================================
def float_to_q88(val):
    return int(round(val * Config.SCALE))

def export_multi_sound_weights(gans, sound_names, prefix="audio"):
    """Export concatenated weight files for multi-sound weight bank."""
    def write_concat_mem(filename, arrays):
        with open(filename, 'w') as f:
            for arr in arrays:
                for val in arr.flatten():
                    q = float_to_q88(val)
                    f.write(f"{q & 0xFFFF:04X}\n")
        per = arrays[0].size
        total = sum(a.size for a in arrays)
        print(f"  {os.path.basename(filename)}: {len(arrays)} sounds x {per} = {total} values")

    n = len(gans)
    print(f"\nExporting multi-sound weights ({n} sounds):")
    for i, name in enumerate(sound_names):
        print(f"  [{i}] {name}")

    write_concat_mem(f"{prefix}_w_g2.mem", [g.W_g2 for g in gans])
    write_concat_mem(f"{prefix}_b_g2.mem", [g.b_g2 for g in gans])
    write_concat_mem(f"{prefix}_w_g3.mem", [g.W_g3 for g in gans])
    write_concat_mem(f"{prefix}_b_g3.mem", [g.b_g3 for g in gans])
    write_concat_mem(f"{prefix}_w_d2.mem", [g.W_d2 for g in gans])
    write_concat_mem(f"{prefix}_b_d2.mem", [g.b_d2 for g in gans])
    write_concat_mem(f"{prefix}_w_d3.mem", [g.W_d3 for g in gans])
    write_concat_mem(f"{prefix}_b_d3.mem", [g.b_d3 for g in gans])

# =============================================================================
# MAIN
# =============================================================================
if __name__ == "__main__":
    print("=" * 64)
    print("AUDIO SYNTHESIZER GAN - GOLDEN MODEL (MULTI-SOUND)")
    print("29th LSI Design Contest")
    print("Same architecture as Sprite GAN: 4 -> 16 -> 64")
    print("=" * 64)

    waveforms = get_waveform_data()
    sound_names = list(waveforms.keys())

    # Show all target waveforms
    print(f"\n{len(sound_names)} target waveforms:")
    for name, wave in waveforms.items():
        print_waveform(wave, name)

    # Train all 8 sounds
    trained_gans = {}
    z_test = np.array([[0.5], [-0.3], [0.7], [-0.1]])

    for name in sound_names:
        print(f"\n{'='*64}")
        print(f"TRAINING [{sound_names.index(name)}]: {name.upper()}")
        print(f"{'='*64}")

        gan = AudioGAN(seed=42)
        x_real = waveforms[name]
        print_waveform(x_real, f"Target: {name}")

        gan.train(x_real, epochs=3001, print_every=500)

        # Verify
        generated = gan.generator_forward(z_test).flatten()
        mse = np.mean((generated - x_real)**2)
        print_waveform(generated, f"Generated ({name})")
        print(f"  Final MSE: {mse:.6f}")

        trained_gans[name] = (gan, mse)

    # Export weights
    print(f"\n{'='*64}")
    print("MULTI-SOUND WEIGHT EXPORT")
    print(f"{'='*64}")

    export_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'weights')
    os.makedirs(export_dir, exist_ok=True)

    gans_ordered = [trained_gans[name][0] for name in sound_names]
    export_multi_sound_weights(gans_ordered, sound_names,
                               os.path.join(export_dir, 'audio'))

    # Summary
    total_gen = len(sound_names) * (Config.G_HIDDEN * Config.G_INPUT + Config.G_HIDDEN +
                                     Config.N_SAMPLES * Config.G_HIDDEN + Config.N_SAMPLES)
    print(f"\n{'='*64}")
    print("ACCURACY SUMMARY")
    print(f"{'='*64}")
    print(f"{'Sound':<12} {'MSE':>10}")
    print("-" * 24)
    for name in sound_names:
        _, mse = trained_gans[name]
        print(f"{name:<12} {mse:>10.6f}")
    print(f"\nTotal generator entries: {total_gen}")
    print(f"Storage: {total_gen * 16} bits = {total_gen * 16 / (36*1024):.2f} BRAM36 blocks")
