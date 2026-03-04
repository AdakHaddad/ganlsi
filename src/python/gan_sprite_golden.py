"""
8x8 Pixel Art Sprite Generator - GAN Golden Model
Target: 29th LSI Design Contest (Level 4 - Advanced)
Board: Basys 3 (Artix-7)

Architecture:
  Generator:     4 inputs -> 16 hidden (ReLU) -> 64 outputs (Sigmoid)
  Discriminator: 64 inputs -> 16 hidden (ReLU) -> 1 output (Sigmoid)

Fixed-point: Q8.8 (16-bit signed, 8 fractional bits)
"""

import numpy as np
np.set_printoptions(precision=4, suppress=True, linewidth=120)

# =============================================================================
# CONFIGURATION
# =============================================================================
class Config:
    IMG_SIZE = 8            # 8x8 images
    IMG_PIXELS = 64         # Flattened size
    D_HIDDEN = 16           # Discriminator hidden units
    G_INPUT = 4             # Generator input (latent space)
    G_HIDDEN = 16           # Generator hidden units
    LEARNING_RATE = 0.01    # Higher LR for faster convergence on simple patterns
    EPSILON = 1e-15         # Numerical stability
    FRAC_BITS = 8           # Q8.8 format
    SCALE = 256             # 2^8

# =============================================================================
# 8x8 SPRITE TRAINING DATA
# =============================================================================
def get_sprite_data():
    """Define 8x8 binary sprite patterns."""
    sprites = {}

    # Smiley face
    sprites['smiley'] = np.array([
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 1, 0, 0, 0, 0, 1, 0],
        [1, 0, 1, 0, 0, 1, 0, 1],
        [1, 0, 0, 0, 0, 0, 0, 1],
        [1, 0, 1, 0, 0, 1, 0, 1],
        [1, 0, 0, 1, 1, 0, 0, 1],
        [0, 1, 0, 0, 0, 0, 1, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
    ], dtype=float)

    # Heart
    sprites['heart'] = np.array([
        [0, 1, 1, 0, 0, 1, 1, 0],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [0, 1, 1, 1, 1, 1, 1, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 0, 0, 1, 1, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0],
    ], dtype=float)

    # Arrow right
    sprites['arrow'] = np.array([
        [0, 0, 0, 1, 0, 0, 0, 0],
        [0, 0, 0, 1, 1, 0, 0, 0],
        [1, 1, 1, 1, 1, 1, 0, 0],
        [1, 1, 1, 1, 1, 1, 1, 0],
        [1, 1, 1, 1, 1, 1, 1, 0],
        [1, 1, 1, 1, 1, 1, 0, 0],
        [0, 0, 0, 1, 1, 0, 0, 0],
        [0, 0, 0, 1, 0, 0, 0, 0],
    ], dtype=float)

    # Diamond
    sprites['diamond'] = np.array([
        [0, 0, 0, 1, 1, 0, 0, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 1, 1, 1, 1, 1, 1, 0],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [0, 1, 1, 1, 1, 1, 1, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 0, 0, 1, 1, 0, 0, 0],
    ], dtype=float)

    # Star
    sprites['star'] = np.array([
        [0, 0, 0, 1, 1, 0, 0, 0],
        [0, 0, 0, 1, 1, 0, 0, 0],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [0, 1, 1, 1, 1, 1, 1, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 1, 1, 0, 0, 1, 1, 0],
        [1, 1, 0, 0, 0, 0, 1, 1],
        [1, 0, 0, 0, 0, 0, 0, 1],
    ], dtype=float)

    # Cross (scaled up from 3x3)
    sprites['cross'] = np.array([
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
    ], dtype=float)

    # Invader (space invader style)
    sprites['invader'] = np.array([
        [0, 0, 1, 0, 0, 0, 1, 0],
        [0, 0, 0, 1, 0, 1, 0, 0],
        [0, 0, 1, 1, 1, 1, 0, 0],
        [0, 1, 1, 0, 1, 1, 1, 0],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 0, 1, 1, 1, 1, 0, 1],
        [1, 0, 1, 0, 0, 1, 0, 1],
        [0, 0, 0, 1, 1, 0, 0, 0],
    ], dtype=float)

    # Skull
    sprites['skull'] = np.array([
        [0, 1, 1, 1, 1, 1, 1, 0],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1, 0, 1, 1, 0, 1, 1],
        [1, 1, 0, 1, 1, 0, 1, 1],
        [1, 1, 1, 1, 1, 1, 1, 1],
        [0, 1, 1, 0, 0, 1, 1, 0],
        [0, 1, 0, 1, 1, 0, 1, 0],
        [0, 0, 1, 0, 0, 1, 0, 0],
    ], dtype=float)

    return sprites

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
# SPRITE GAN CLASS
# =============================================================================
class SpriteGAN:
    def __init__(self, seed=42):
        rng = np.random.RandomState(seed)
        # Xavier initialization
        g_scale2 = np.sqrt(2.0 / Config.G_INPUT)
        g_scale3 = np.sqrt(2.0 / Config.G_HIDDEN)
        d_scale2 = np.sqrt(2.0 / Config.IMG_PIXELS)
        d_scale3 = np.sqrt(2.0 / Config.D_HIDDEN)

        # Generator weights
        self.W_g2 = rng.randn(Config.G_HIDDEN, Config.G_INPUT) * g_scale2
        self.W_g3 = rng.randn(Config.IMG_PIXELS, Config.G_HIDDEN) * g_scale3
        self.b_g2 = np.zeros((Config.G_HIDDEN, 1))
        self.b_g3 = np.zeros((Config.IMG_PIXELS, 1))

        # Discriminator weights
        self.W_d2 = rng.randn(Config.D_HIDDEN, Config.IMG_PIXELS) * d_scale2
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

        self.cache['g_z'] = z
        self.cache['g_z2'] = z_g2
        self.cache['g_a2'] = a_g2
        self.cache['g_z3'] = z_g3
        self.cache['g_x'] = x_fake
        return x_fake

    def discriminator_forward(self, x):
        x = x.reshape(-1, 1)
        z_d2 = self.W_d2 @ x + self.b_d2
        a_d2 = relu(z_d2)
        z_d3 = self.W_d3 @ a_d2 + self.b_d3
        y = sigmoid(z_d3)

        self.cache['d_x'] = x
        self.cache['d_z2'] = z_d2
        self.cache['d_a2'] = a_d2
        self.cache['d_z3'] = z_d3
        self.cache['d_y'] = y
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
        # --- Train Discriminator on real ---
        y_real = self.discriminator_forward(x_real)
        d_loss_real = self.bce_loss(y_real, 1.0)
        dW_d2_r, db_d2_r, dW_d3_r, db_d3_r = self.discriminator_backward(y_real, 1.0)

        # --- Train Discriminator on fake ---
        x_fake = self.generator_forward(z_noise)
        y_fake = self.discriminator_forward(x_fake)
        d_loss_fake = self.bce_loss(y_fake, 0.0)
        dW_d2_f, db_d2_f, dW_d3_f, db_d3_f = self.discriminator_backward(y_fake, 0.0)

        # Update D
        self.W_d2 -= lr * (dW_d2_r + dW_d2_f) / 2
        self.b_d2 -= lr * (db_d2_r + db_d2_f) / 2
        self.W_d3 -= lr * (dW_d3_r + dW_d3_f) / 2
        self.b_d3 -= lr * (db_d3_r + db_d3_f) / 2

        # --- Train Generator ---
        x_fake = self.generator_forward(z_noise)
        y_fake = self.discriminator_forward(x_fake)
        g_loss = self.bce_loss(y_fake, 1.0)

        # Backprop through D to get gradient w.r.t. x_fake
        dz3 = np.array([[y_fake - 1.0]])
        da2 = self.W_d3.T @ dz3
        dz2 = da2 * relu_derivative(self.cache['d_z2'])
        dx_fake = self.W_d2.T @ dz2

        # Backprop through G
        dW_g2, db_g2, dW_g3, db_g3 = self.generator_backward(dx_fake)
        self.W_g2 -= lr * dW_g2
        self.b_g2 -= lr * db_g2
        self.W_g3 -= lr * dW_g3
        self.b_g3 -= lr * db_g3

        return d_loss_real, d_loss_fake, g_loss

    def train(self, x_real, epochs=1000, print_every=100):
        """Train GAN on a single target sprite."""
        x_real_flat = x_real.flatten().reshape(-1, 1)
        losses = []

        for epoch in range(epochs):
            z_noise = np.random.randn(Config.G_INPUT, 1) * 0.5
            d_lr, d_lf, g_l = self.train_step(x_real_flat, z_noise)

            if epoch % print_every == 0:
                # Generate sample
                z_test = np.random.randn(Config.G_INPUT, 1) * 0.5
                generated = self.generator_forward(z_test)
                accuracy = np.mean((generated.flatten() > 0.5).astype(float) == x_real.flatten())
                losses.append((epoch, d_lr, d_lf, g_l, accuracy))
                print(f"Epoch {epoch:5d} | D_real={d_lr:.4f} D_fake={d_lf:.4f} G={g_l:.4f} | Acc={accuracy*100:.1f}%")

        return losses

# =============================================================================
# VISUALIZATION
# =============================================================================
def print_sprite(img, title=""):
    """Print 8x8 sprite as ASCII art."""
    if title:
        print(f"\n{title}:")
    img = img.reshape(Config.IMG_SIZE, Config.IMG_SIZE)
    print("+" + "-" * 16 + "+")
    for row in img:
        line = "|"
        for pixel in row:
            line += "##" if pixel > 0.5 else ".."
        line += "|"
        print(line)
    print("+" + "-" * 16 + "+")

# =============================================================================
# FIXED-POINT EXPORT
# =============================================================================
def float_to_q88(val):
    """Convert float to Q8.8 integer."""
    return int(round(val * Config.SCALE))

def export_weights_verilog(gan, filename="sprite_weights.vh"):
    """Export weights as Verilog hex file for readmemh."""
    with open(filename, 'w') as f:
        f.write("// Generator Layer 2 weights: W_g2[G_HIDDEN][G_INPUT]\n")
        for i in range(Config.G_HIDDEN):
            for j in range(Config.G_INPUT):
                val = float_to_q88(gan.W_g2[i, j])
                f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Generator Layer 2 biases: b_g2[G_HIDDEN]\n")
        for i in range(Config.G_HIDDEN):
            val = float_to_q88(gan.b_g2[i, 0])
            f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Generator Layer 3 weights: W_g3[IMG_PIXELS][G_HIDDEN]\n")
        for i in range(Config.IMG_PIXELS):
            for j in range(Config.G_HIDDEN):
                val = float_to_q88(gan.W_g3[i, j])
                f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Generator Layer 3 biases: b_g3[IMG_PIXELS]\n")
        for i in range(Config.IMG_PIXELS):
            val = float_to_q88(gan.b_g3[i, 0])
            f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Discriminator Layer 2 weights: W_d2[D_HIDDEN][IMG_PIXELS]\n")
        for i in range(Config.D_HIDDEN):
            for j in range(Config.IMG_PIXELS):
                val = float_to_q88(gan.W_d2[i, j])
                f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Discriminator Layer 2 biases: b_d2[D_HIDDEN]\n")
        for i in range(Config.D_HIDDEN):
            val = float_to_q88(gan.b_d2[i, 0])
            f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Discriminator Layer 3 weights: W_d3[1][D_HIDDEN]\n")
        for j in range(Config.D_HIDDEN):
            val = float_to_q88(gan.W_d3[0, j])
            f.write(f"{val & 0xFFFF:04X}\n")

        f.write(f"\n// Discriminator Layer 3 bias: b_d3\n")
        val = float_to_q88(gan.b_d3[0, 0])
        f.write(f"{val & 0xFFFF:04X}\n")

    print(f"\nWeights exported to {filename}")

    # Also export as Verilog initial block parameters
    param_file = filename.replace('.vh', '_params.vh')
    with open(param_file, 'w') as f:
        f.write("// Auto-generated weight initialization\n")
        f.write(f"// Architecture: G({Config.G_INPUT}->{Config.G_HIDDEN}->{Config.IMG_PIXELS}), ")
        f.write(f"D({Config.IMG_PIXELS}->{Config.D_HIDDEN}->1)\n\n")

        # Generator L2
        f.write("// Generator Layer 2: W_g2[G_HIDDEN][G_INPUT]\n")
        for i in range(Config.G_HIDDEN):
            for j in range(Config.G_INPUT):
                val = float_to_q88(gan.W_g2[i, j])
                f.write(f"W_g2[{i*Config.G_INPUT + j}] = 16'sd{val}; // {gan.W_g2[i,j]:.4f}\n")

        # Generator L3
        f.write(f"\n// Generator Layer 3: W_g3[IMG_PIXELS][G_HIDDEN]\n")
        for i in range(Config.IMG_PIXELS):
            for j in range(Config.G_HIDDEN):
                val = float_to_q88(gan.W_g3[i, j])
                f.write(f"W_g3[{i*Config.G_HIDDEN + j}] = 16'sd{val}; // {gan.W_g3[i,j]:.4f}\n")

        # Discriminator L2
        f.write(f"\n// Discriminator Layer 2: W_d2[D_HIDDEN][IMG_PIXELS]\n")
        for i in range(Config.D_HIDDEN):
            for j in range(Config.IMG_PIXELS):
                val = float_to_q88(gan.W_d2[i, j])
                f.write(f"W_d2[{i*Config.IMG_PIXELS + j}] = 16'sd{val}; // {gan.W_d2[i,j]:.4f}\n")

        # Discriminator L3
        f.write(f"\n// Discriminator Layer 3: W_d3[D_HIDDEN]\n")
        for j in range(Config.D_HIDDEN):
            val = float_to_q88(gan.W_d3[0, j])
            f.write(f"W_d3[{j}] = 16'sd{val}; // {gan.W_d3[0,j]:.4f}\n")

    print(f"Parameters exported to {param_file}")

def export_weights_readmemh(gan, prefix="sprite"):
    """Export weights as separate .mem files for $readmemh."""
    def write_mem(filename, data_2d):
        with open(filename, 'w') as f:
            rows, cols = data_2d.shape
            for i in range(rows):
                for j in range(cols):
                    val = float_to_q88(data_2d[i, j])
                    f.write(f"{val & 0xFFFF:04X}\n")
        print(f"  Wrote {filename} ({data_2d.shape[0]}x{data_2d.shape[1]} = {data_2d.size} values)")

    def write_mem_1d(filename, data_1d):
        with open(filename, 'w') as f:
            for val in data_1d.flatten():
                q = float_to_q88(val)
                f.write(f"{q & 0xFFFF:04X}\n")
        print(f"  Wrote {filename} ({data_1d.size} values)")

    print("\nExporting .mem files for $readmemh:")
    write_mem(f"{prefix}_w_g2.mem", gan.W_g2)
    write_mem_1d(f"{prefix}_b_g2.mem", gan.b_g2)
    write_mem(f"{prefix}_w_g3.mem", gan.W_g3)
    write_mem_1d(f"{prefix}_b_g3.mem", gan.b_g3)
    write_mem(f"{prefix}_w_d2.mem", gan.W_d2)
    write_mem_1d(f"{prefix}_b_d2.mem", gan.b_d2)
    write_mem(f"{prefix}_w_d3.mem", gan.W_d3)
    write_mem_1d(f"{prefix}_b_d3.mem", gan.b_d3)

def export_multi_sprite_weights(gans, sprite_names, prefix="sprite"):
    """Export concatenated generator weight files for multi-sprite weight bank.

    Layout in each .mem file: [sprite_0 data] [sprite_1 data] ... [sprite_N data]
    The RTL generator uses sprite_sel to compute a base offset into each array.
    """
    def write_concat_mem(filename, arrays):
        with open(filename, 'w') as f:
            for arr in arrays:
                for val in arr.flatten():
                    q = float_to_q88(val)
                    f.write(f"{q & 0xFFFF:04X}\n")
        per_sprite = arrays[0].size
        total = sum(a.size for a in arrays)
        print(f"  {filename}: {len(arrays)} sprites x {per_sprite} = {total} values")

    n = len(gans)
    print(f"\nExporting multi-sprite weights ({n} sprites):")
    for i, name in enumerate(sprite_names):
        print(f"  [{i}] {name}")

    # Generator weights (used on FPGA)
    write_concat_mem(f"{prefix}_w_g2.mem", [g.W_g2 for g in gans])
    write_concat_mem(f"{prefix}_b_g2.mem", [g.b_g2 for g in gans])
    write_concat_mem(f"{prefix}_w_g3.mem", [g.W_g3 for g in gans])
    write_concat_mem(f"{prefix}_b_g3.mem", [g.b_g3 for g in gans])

    # Discriminator weights (for reference/simulation only)
    write_concat_mem(f"{prefix}_w_d2.mem", [g.W_d2 for g in gans])
    write_concat_mem(f"{prefix}_b_d2.mem", [g.b_d2 for g in gans])
    write_concat_mem(f"{prefix}_w_d3.mem", [g.W_d3 for g in gans])
    write_concat_mem(f"{prefix}_b_d3.mem", [g.b_d3 for g in gans])

    total_gen = n * (Config.G_HIDDEN * Config.G_INPUT + Config.G_HIDDEN +
                     Config.IMG_PIXELS * Config.G_HIDDEN + Config.IMG_PIXELS)
    print(f"\n  Total generator entries: {total_gen}")
    print(f"  Storage: {total_gen * 16} bits = {total_gen * 16 / (36*1024):.2f} BRAM36 blocks")

# =============================================================================
# FIXED-POINT SIMULATION
# =============================================================================
def simulate_fixed_point(gan, z):
    """Simulate the generator in Q8.8 fixed-point (matches RTL behavior)."""
    SCALE = Config.SCALE

    def q88(val):
        return int(round(val * SCALE))

    def q88_mul(a, b):
        """Fixed-point multiply with truncation (matches RTL >> FRAC_BITS)."""
        return (a * b) >> Config.FRAC_BITS

    z_q = np.array([q88(v) for v in z.flatten()])

    # Layer 2: hidden = ReLU(W_g2 @ z + b_g2)
    hidden = []
    for i in range(Config.G_HIDDEN):
        acc = q88(gan.b_g2[i, 0]) << Config.FRAC_BITS  # 32-bit accumulator
        for j in range(Config.G_INPUT):
            w = q88(gan.W_g2[i, j])
            acc += w * z_q[j]
        z2 = (acc >> Config.FRAC_BITS) & 0xFFFF
        if z2 & 0x8000:  # negative
            z2 = z2 - 0x10000
        a2 = max(0, z2)  # ReLU
        hidden.append(a2)

    # Layer 3: output = Sigmoid(W_g3 @ hidden + b_g3)
    outputs = []
    for i in range(Config.IMG_PIXELS):
        acc = q88(gan.b_g3[i, 0]) << Config.FRAC_BITS
        for j in range(Config.G_HIDDEN):
            w = q88(gan.W_g3[i, j])
            acc += w * hidden[j]
        z3 = (acc >> Config.FRAC_BITS) & 0xFFFF
        if z3 & 0x8000:
            z3 = z3 - 0x10000
        # Sigmoid approximation (matches LUT)
        sig = sigmoid(z3 / SCALE) * SCALE
        outputs.append(int(round(sig)))

    return np.array(outputs) / SCALE

# =============================================================================
# WEIGHT STATISTICS
# =============================================================================
def print_weight_stats(gan):
    """Print weight statistics for resource estimation."""
    total_weights = (Config.G_HIDDEN * Config.G_INPUT +
                     Config.IMG_PIXELS * Config.G_HIDDEN +
                     Config.D_HIDDEN * Config.IMG_PIXELS +
                     1 * Config.D_HIDDEN)
    total_biases = Config.G_HIDDEN + Config.IMG_PIXELS + Config.D_HIDDEN + 1
    total_params = total_weights + total_biases

    print(f"\n{'='*60}")
    print(f"NETWORK STATISTICS")
    print(f"{'='*60}")
    print(f"Generator:     {Config.G_INPUT} -> {Config.G_HIDDEN} -> {Config.IMG_PIXELS}")
    print(f"Discriminator: {Config.IMG_PIXELS} -> {Config.D_HIDDEN} -> 1")
    print(f"")
    print(f"Generator L2 weights:     {Config.G_HIDDEN} x {Config.G_INPUT} = {Config.G_HIDDEN * Config.G_INPUT}")
    print(f"Generator L3 weights:     {Config.IMG_PIXELS} x {Config.G_HIDDEN} = {Config.IMG_PIXELS * Config.G_HIDDEN}")
    print(f"Discriminator L2 weights: {Config.D_HIDDEN} x {Config.IMG_PIXELS} = {Config.D_HIDDEN * Config.IMG_PIXELS}")
    print(f"Discriminator L3 weights: 1 x {Config.D_HIDDEN} = {Config.D_HIDDEN}")
    print(f"")
    print(f"Total weights: {total_weights}")
    print(f"Total biases:  {total_biases}")
    print(f"Total params:  {total_params}")
    print(f"Storage:       {total_params * 16} bits = {total_params * 2} bytes")
    print(f"BRAM usage:    {total_params * 16 / (36 * 1024):.2f} BRAM36 blocks")

# =============================================================================
# MAIN
# =============================================================================
if __name__ == "__main__":
    print("=" * 60)
    print("8x8 SPRITE GAN - GOLDEN MODEL (MULTI-SPRITE)")
    print("29th LSI Design Contest")
    print("=" * 60)

    sprites = get_sprite_data()
    sprite_names = list(sprites.keys())

    # Print all available sprites
    print(f"\n{len(sprite_names)} training sprites:")
    for name, sprite in sprites.items():
        print_sprite(sprite, name)

    # Train all 8 sprites
    trained_gans = {}
    z_test = np.array([[0.5], [-0.3], [0.7], [-0.1]])

    for sprite_name in sprite_names:
        print(f"\n{'='*60}")
        print(f"TRAINING [{sprite_names.index(sprite_name)}]: {sprite_name.upper()}")
        print(f"{'='*60}")

        gan = SpriteGAN(seed=42)
        x_real = sprites[sprite_name]
        print_sprite(x_real, f"Target: {sprite_name}")

        gan.train(x_real, epochs=2001, print_every=500)

        # Verify
        generated = gan.generator_forward(z_test)
        gen_fp = simulate_fixed_point(gan, z_test)
        acc_float = np.mean((generated.flatten() > 0.5).astype(float) == x_real.flatten())
        acc_fp = np.mean((gen_fp > 0.5).astype(float) == x_real.flatten())
        print(f"Accuracy: float={acc_float*100:.1f}%  Q8.8={acc_fp*100:.1f}%")
        print_sprite(generated, f"Generated ({sprite_name})")

        trained_gans[sprite_name] = (gan, acc_float, acc_fp)

    # Export multi-sprite weights
    print(f"\n{'='*60}")
    print("MULTI-SPRITE WEIGHT EXPORT")
    print(f"{'='*60}")

    import os
    export_dir = os.path.join(os.path.dirname(__file__), '..', 'weights')
    os.makedirs(export_dir, exist_ok=True)

    gans_ordered = [trained_gans[name][0] for name in sprite_names]
    export_multi_sprite_weights(gans_ordered, sprite_names,
                                os.path.join(export_dir, 'sprite'))

    print_weight_stats(gans_ordered[0])
    n = len(sprite_names)
    gen_per_sprite = (Config.G_HIDDEN * Config.G_INPUT + Config.G_HIDDEN +
                      Config.IMG_PIXELS * Config.G_HIDDEN + Config.IMG_PIXELS)
    print(f"\nMulti-sprite ({n} sprites):")
    print(f"  Generator params per sprite: {gen_per_sprite}")
    print(f"  Total: {n * gen_per_sprite} values = {n * gen_per_sprite * 16} bits")
    print(f"  BRAM: {n * gen_per_sprite * 16 / (36*1024):.2f} BRAM36 blocks")

    # Summary table
    print(f"\n{'='*60}")
    print("ACCURACY SUMMARY")
    print(f"{'='*60}")
    print(f"{'Sprite':<12} {'Float':>8} {'Q8.8':>8}")
    print("-" * 30)
    for name in sprite_names:
        _, af, aq = trained_gans[name]
        print(f"{name:<12} {af*100:>7.1f}% {aq*100:>7.1f}%")
