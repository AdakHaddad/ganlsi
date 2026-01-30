"""
GAN Golden Model - Python Implementation
Target: 29th LSI Design Contest (Level 4 - Advanced)
Board: Basys 3 (Artix-7)

This model serves as the software reference for hardware verification.
Target BCE Loss: 0.7168 for real image at Epoch 0
"""

import numpy as np
np.set_printoptions(precision=6, suppress=True)

# =============================================================================
# CONFIGURATION
# =============================================================================
class Config:
    IMG_SIZE = 3          # 3x3 images
    IMG_PIXELS = 9        # Flattened size
    D_HIDDEN = 3          # Discriminator hidden units
    G_INPUT = 2           # Generator input (latent space)
    G_HIDDEN = 3          # Generator hidden units
    LEARNING_RATE = 0.001
    EPSILON = 1e-15       # Numerical stability

# =============================================================================
# ACTIVATION FUNCTIONS
# =============================================================================
def relu(z):
    return np.maximum(0, z)

def relu_derivative(z):
    return (z > 0).astype(float)

def sigmoid(z):
    # Clip to prevent overflow
    z = np.clip(z, -500, 500)
    return 1.0 / (1.0 + np.exp(-z))

def sigmoid_derivative(y):
    # Derivative given sigmoid output y
    return y * (1 - y)

# =============================================================================
# INITIAL WEIGHTS (From Contest Specification)
# =============================================================================

# Discriminator weights
W_d2 = np.array([
    [-0.0809,  0.0325, -0.1712,  0.0319, -0.0030,  0.1093,  0.0077, -0.0007,  0.0371],
    [-0.2944, -0.0755, -0.0102,  0.0313, -0.0165,  0.1109, -0.1214,  0.1533, -0.0226],
    [ 0.1438,  0.1370, -0.0241, -0.0865,  0.0628, -0.0864, -0.1114, -0.0770,  0.1117]
])

W_d3 = np.array([[-0.1088, 0.0033, 0.0553]])

# Generator weights
W_g2 = np.array([
    [ 0.0538,  0.0862],
    [ 0.1834,  0.0319],
    [-0.2259, -0.1308]
])

W_g3 = np.array([
    [-0.0434, -0.0205,  0.0489],
    [ 0.0343, -0.0124,  0.1035],
    [ 0.3578,  0.1490,  0.0727],
    [ 0.2769,  0.1409, -0.0303],
    [-0.1350,  0.1417,  0.0294],
    [ 0.3035,  0.0671, -0.0787],
    [ 0.0725, -0.1207,  0.0888],
    [-0.0063,  0.0717, -0.1147],
    [ 0.0715,  0.1630, -0.1069]
])

# Biases (initialized to 0 per spec)
b_d2 = np.zeros((Config.D_HIDDEN, 1))
b_d3 = np.zeros((1, 1))
b_g2 = np.zeros((Config.G_HIDDEN, 1))
b_g3 = np.zeros((Config.IMG_PIXELS, 1))

# =============================================================================
# GAN CLASS
# =============================================================================
class SimpleGAN:
    def __init__(self):
        # Discriminator
        self.W_d2 = W_d2.copy()
        self.W_d3 = W_d3.copy()
        self.b_d2 = b_d2.copy()
        self.b_d3 = b_d3.copy()

        # Generator
        self.W_g2 = W_g2.copy()
        self.W_g3 = W_g3.copy()
        self.b_g2 = b_g2.copy()
        self.b_g3 = b_g3.copy()

        # Cache for backprop
        self.cache = {}

    def discriminator_forward(self, x):
        """
        Forward pass through discriminator
        x: (9, 1) input image
        Returns: probability that image is real
        """
        x = x.reshape(-1, 1)

        # Hidden layer
        z_d2 = self.W_d2 @ x + self.b_d2  # (3, 1)
        a_d2 = relu(z_d2)                  # (3, 1)

        # Output layer
        z_d3 = self.W_d3 @ a_d2 + self.b_d3  # (1, 1)
        y = sigmoid(z_d3)                      # (1, 1)

        # Cache for backprop
        self.cache['d_x'] = x
        self.cache['d_z2'] = z_d2
        self.cache['d_a2'] = a_d2
        self.cache['d_z3'] = z_d3
        self.cache['d_y'] = y

        return y[0, 0]

    def generator_forward(self, z):
        """
        Forward pass through generator
        z: (2, 1) latent vector
        Returns: (9, 1) generated image
        """
        z = z.reshape(-1, 1)

        # Hidden layer
        z_g2 = self.W_g2 @ z + self.b_g2   # (3, 1)
        a_g2 = relu(z_g2)                   # (3, 1)

        # Output layer
        z_g3 = self.W_g3 @ a_g2 + self.b_g3  # (9, 1)
        x_fake = sigmoid(z_g3)                # (9, 1)

        # Cache for backprop
        self.cache['g_z'] = z
        self.cache['g_z2'] = z_g2
        self.cache['g_a2'] = a_g2
        self.cache['g_z3'] = z_g3
        self.cache['g_x'] = x_fake

        return x_fake

    def bce_loss(self, y_pred, y_true):
        """Binary Cross Entropy Loss"""
        y_pred = np.clip(y_pred, Config.EPSILON, 1 - Config.EPSILON)
        return -y_true * np.log(y_pred) - (1 - y_true) * np.log(1 - y_pred)

    def discriminator_backward(self, y_pred, y_true):
        """
        Backpropagation for discriminator
        Returns gradients for weights and biases
        """
        # Output layer gradient
        # dL/dy = -t/y + (1-t)/(1-y)
        # dy/dz = y(1-y)
        # dL/dz3 = dL/dy * dy/dz = y - t (for BCE with sigmoid)
        dz3 = np.array([[y_pred - y_true]])  # (1, 1)

        dW_d3 = dz3 * self.cache['d_a2'].T  # (1, 3)
        db_d3 = dz3  # (1, 1)

        # Hidden layer gradient
        da2 = self.W_d3.T @ dz3  # (3, 1)
        dz2 = da2 * relu_derivative(self.cache['d_z2'])  # (3, 1)

        dW_d2 = dz2 @ self.cache['d_x'].T  # (3, 9)
        db_d2 = dz2  # (3, 1)

        return dW_d2, db_d2, dW_d3, db_d3

    def generator_backward(self, d_loss_dx):
        """
        Backpropagation for generator
        d_loss_dx: gradient of loss w.r.t. generator output
        """
        # Output layer
        dx = d_loss_dx.reshape(-1, 1)  # (9, 1)
        dz3 = dx * sigmoid_derivative(self.cache['g_x'])  # (9, 1)

        dW_g3 = dz3 @ self.cache['g_a2'].T  # (9, 3)
        db_g3 = dz3  # (9, 1)

        # Hidden layer
        da2 = self.W_g3.T @ dz3  # (3, 1)
        dz2 = da2 * relu_derivative(self.cache['g_z2'])  # (3, 1)

        dW_g2 = dz2 @ self.cache['g_z'].T  # (3, 2)
        db_g2 = dz2  # (3, 1)

        return dW_g2, db_g2, dW_g3, db_g3

    def update_discriminator(self, dW_d2, db_d2, dW_d3, db_d3, lr=Config.LEARNING_RATE):
        """Update discriminator weights"""
        self.W_d2 -= lr * dW_d2
        self.b_d2 -= lr * db_d2
        self.W_d3 -= lr * dW_d3
        self.b_d3 -= lr * db_d3

    def update_generator(self, dW_g2, db_g2, dW_g3, db_g3, lr=Config.LEARNING_RATE):
        """Update generator weights"""
        self.W_g2 -= lr * dW_g2
        self.b_g2 -= lr * db_g2
        self.W_g3 -= lr * dW_g3
        self.b_g3 -= lr * db_g3

    def train_step(self, x_real, z_noise):
        """
        Single training step
        Returns: d_loss_real, d_loss_fake, g_loss
        """
        # === Train Discriminator ===
        # On real image
        y_real = self.discriminator_forward(x_real)
        d_loss_real = self.bce_loss(y_real, 1.0)
        dW_d2_r, db_d2_r, dW_d3_r, db_d3_r = self.discriminator_backward(y_real, 1.0)

        # On fake image
        x_fake = self.generator_forward(z_noise)
        y_fake = self.discriminator_forward(x_fake)
        d_loss_fake = self.bce_loss(y_fake, 0.0)
        dW_d2_f, db_d2_f, dW_d3_f, db_d3_f = self.discriminator_backward(y_fake, 0.0)

        # Update discriminator (average gradients)
        self.update_discriminator(
            (dW_d2_r + dW_d2_f) / 2,
            (db_d2_r + db_d2_f) / 2,
            (dW_d3_r + dW_d3_f) / 2,
            (db_d3_r + db_d3_f) / 2
        )

        # === Train Generator ===
        # Generate fake and get discriminator response
        x_fake = self.generator_forward(z_noise)
        y_fake = self.discriminator_forward(x_fake)
        g_loss = self.bce_loss(y_fake, 1.0)  # Generator wants D to output 1

        # Backprop through D to get gradient w.r.t. x_fake
        dz3 = np.array([[y_fake - 1.0]])
        da2 = self.W_d3.T @ dz3
        dz2 = da2 * relu_derivative(self.cache['d_z2'])
        dx_fake = self.W_d2.T @ dz2

        # Backprop through G
        dW_g2, db_g2, dW_g3, db_g3 = self.generator_backward(dx_fake)
        self.update_generator(dW_g2, db_g2, dW_g3, db_g3)

        return d_loss_real, d_loss_fake, g_loss


# =============================================================================
# MAIN - VERIFICATION
# =============================================================================
if __name__ == "__main__":
    print("=" * 60)
    print("GAN GOLDEN MODEL - VERIFICATION")
    print("Target: BCE Loss = 0.7168 for Real Image at Epoch 0")
    print("=" * 60)

    # Create GAN
    gan = SimpleGAN()

    # Real image: Cross pattern (3x3)
    # 0 1 0
    # 1 1 1
    # 0 1 0
    x_real = np.array([[0], [1], [0], [1], [1], [1], [0], [1], [0]], dtype=float)

    print("\nReal Image (3x3 Cross Pattern):")
    print(x_real.reshape(3, 3))

    # Forward pass through discriminator
    print("\n--- Discriminator Forward Pass ---")
    y_real = gan.discriminator_forward(x_real)

    print(f"z_d2 (pre-ReLU):  {gan.cache['d_z2'].flatten()}")
    print(f"a_d2 (post-ReLU): {gan.cache['d_a2'].flatten()}")
    print(f"z_d3 (pre-sigmoid): {gan.cache['d_z3'].flatten()[0]:.6f}")
    print(f"y (D output): {y_real:.6f}")

    # BCE Loss
    loss = gan.bce_loss(y_real, 1.0)
    print(f"\n--- Loss Calculation ---")
    print(f"BCE Loss (computed): {loss:.4f}")
    print(f"BCE Loss (target):   0.7168")
    print(f"Difference:          {abs(loss - 0.7168):.4f}")

    # Analysis
    print(f"\n--- Analysis ---")
    print(f"With zero biases and these weights:")
    print(f"  y = {y_real:.6f}")
    print(f"  BCE = -log({y_real:.6f}) = {loss:.4f}")
    print(f"\nFor BCE = 0.7168, we need y = exp(-0.7168) = {np.exp(-0.7168):.6f}")

    # Generator test
    print("\n--- Generator Forward Pass ---")
    z_noise = np.array([[0.5], [0.5]])
    x_fake = gan.generator_forward(z_noise)
    print(f"Latent input: {z_noise.flatten()}")
    print(f"Generated image (flattened): {x_fake.flatten()}")
    print(f"Generated image (3x3):")
    print(x_fake.reshape(3, 3))

    # Training demo
    print("\n--- Training Demo (5 epochs) ---")
    for epoch in range(5):
        z_noise = np.random.randn(2, 1) * 0.5
        d_loss_r, d_loss_f, g_loss = gan.train_step(x_real, z_noise)
        print(f"Epoch {epoch}: D_loss_real={d_loss_r:.4f}, D_loss_fake={d_loss_f:.4f}, G_loss={g_loss:.4f}")

    print("\n" + "=" * 60)
    print("FIXED-POINT CONVERSION PREVIEW")
    print("=" * 60)

    # Q8.8 format (16-bit: 8 integer, 8 fraction)
    FRAC_BITS = 8
    SCALE = 2 ** FRAC_BITS

    print(f"\nUsing Q8.8 format (1 sign + 7 integer + 8 fraction bits)")
    print(f"Scale factor: {SCALE}")
    print(f"\nW_d2 in fixed-point (first row):")
    fp_row = (W_d2[0] * SCALE).astype(int)
    print(f"  Float:  {W_d2[0]}")
    print(f"  Q8.8:   {fp_row}")
    print(f"  Hex:    {[hex(x & 0xFFFF) for x in fp_row]}")
