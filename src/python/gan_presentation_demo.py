"""
GAN Golden Model - Presentation Demo
Extended training to show cross pattern convergence
"""

import numpy as np
np.set_printoptions(precision=4, suppress=True)

from gan_golden_model import SimpleGAN

def visualize_image(img, threshold=0.5):
    """Convert to binary visualization"""
    img = img.reshape(3, 3)
    result = ""
    for row in img:
        for val in row:
            if val > threshold:
                result += "##"
            else:
                result += ".."
        result += "\n"
    return result

def main():
    print("TRAINING DEMO (Cross Pattern)")

    # Create GAN
    gan = SimpleGAN()

    # Real image: Cross pattern
    x_real = np.array([[0], [1], [0], [1], [1], [1], [0], [1], [0]], dtype=float)

    print("\nTARGET: Real Image (3x3 Cross Pattern)")
    print(visualize_image(x_real))

    # Initial discriminator test
    y_real_init = gan.discriminator_forward(x_real)
    loss_init = gan.bce_loss(y_real_init, 1.0)

    print("INITIAL STATE (Epoch 0):")
    print(f"  D(x_real) = {y_real_init:.4f} (should be close to 1.0)")
    print(f"  BCE Loss  = {loss_init:.4f}")
    print()

    # Training loop
    print("TRAINING PROGRESS")
    print(f"{'Epoch':>6} | {'D_Loss_R':>9} | {'D_Loss_F':>9} | {'G_Loss':>9} | {'D(real)':>8}")

    # Fixed latent vector for visualization
    z_fixed = np.array([[0.5], [0.5]])

    epochs_to_show = [0, 10, 25, 50, 100, 200, 500, 1000]

    for epoch in range(1001):
        # Random latent vector for training
        z_noise = np.random.randn(2, 1) * 0.5

        # Get metrics before training step
        y_real = gan.discriminator_forward(x_real)

        if epoch in epochs_to_show:
            # Generate with fixed z for comparison
            x_gen = gan.generator_forward(z_fixed)
            y_fake = gan.discriminator_forward(x_gen)

            d_loss_r = gan.bce_loss(y_real, 1.0)
            d_loss_f = gan.bce_loss(y_fake, 0.0)

            print(f"{epoch:>6} | {d_loss_r:>9.4f} | {d_loss_f:>9.4f} | {gan.bce_loss(y_fake, 1.0):>9.4f} | {y_real:>8.4f}")

        # Train one step
        gan.train_step(x_real, z_noise)


    # Final results
    print("FINAL RESULTS (After 1000 epochs)")

    # Generate final image
    x_final = gan.generator_forward(z_fixed)
    y_final_real = gan.discriminator_forward(x_real)
    y_final_fake = gan.discriminator_forward(x_final)

    print("\nGENERATED IMAGE:")
    print(visualize_image(x_final))
    print(f"Raw values:\n{x_final.reshape(3,3)}")

    print("\nDISCRIMINATOR OUTPUTS:")
    print(f"  D(x_real) = {y_final_real:.4f} (target: 1.0)")
    print(f"  D(x_fake) = {y_final_fake:.4f} (target: 0.0 for D, 1.0 for G)")

    print("\nFINAL LOSSES:")
    print(f"  D Loss (real): {gan.bce_loss(y_final_real, 1.0):.4f}")
    print(f"  D Loss (fake): {gan.bce_loss(y_final_fake, 0.0):.4f}")
    print(f"  G Loss:        {gan.bce_loss(y_final_fake, 1.0):.4f}")

    # Show evolution with different z values
    print("DIVERSITY TEST - Multiple Latent Vectors")

    z_tests = [
        np.array([[0.0], [0.0]]),
        np.array([[1.0], [0.0]]),
        np.array([[0.0], [1.0]]),
        np.array([[1.0], [1.0]]),
    ]

    for i, z in enumerate(z_tests):
        x_gen = gan.generator_forward(z)
        print(f"\nz = [{z[0,0]:.1f}, {z[1,0]:.1f}]:")
        print(visualize_image(x_gen))

    # Hardware implementation summary
    print("HARDWARE IMPLEMENTATION NOTES")
    print("""
Fixed-Point Format: Q6.10 (16-bit signed)
  - 1 sign bit
  - 5 integer bits (range: -32 to +31)
  - 10 fractional bits (precision: ~0.001)

Weight Storage:
  - W_d2: 3x9 = 27 values
  - W_d3: 1x3 = 3 values
  - W_g2: 3x2 = 6 values
  - W_g3: 9x3 = 27 values
  - Total: 63 weights x 16 bits = 1008 bits

Activation Functions:
  - ReLU: max(0, x) - simple comparison
  - Sigmoid: 256-entry LUT (8-bit input, 16-bit output)

Training Throughput:
  - ~70 cycles per epoch at 100 MHz
  - 1.43 million epochs/second
""")

if __name__ == "__main__":
    main()
