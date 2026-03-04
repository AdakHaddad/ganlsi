"""
Generate figures for the 2-page LSI Contest summary.
Outputs:
  docs/figs/block_diagram.png
  docs/figs/waveform_compare.png

Usage: python generate_figures.py
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
import os
import sys

# Add parent to path so we can import the golden model
sys.path.insert(0, os.path.dirname(__file__))
from audio_gan_golden import AudioGAN, get_waveform_data, Config

OUT_DIR = os.path.join(os.path.dirname(__file__), '..', '..', 'docs', 'figs')
os.makedirs(OUT_DIR, exist_ok=True)


# =============================================================================
# FIGURE 1: Block Diagram
# =============================================================================
def draw_block_diagram():
    fig, ax = plt.subplots(figsize=(7.5, 3.2))
    ax.set_xlim(-0.2, 10.2)
    ax.set_ylim(-0.2, 3.8)
    ax.axis('off')

    box_style = dict(boxstyle='round,pad=0.35', facecolor='#dbeafe', edgecolor='#2563eb', linewidth=1.5)
    box_top   = dict(boxstyle='round,pad=0.35', facecolor='#e0e7ff', edgecolor='#4f46e5', linewidth=2.0)
    box_io    = dict(boxstyle='round,pad=0.25', facecolor='#fef3c7', edgecolor='#d97706', linewidth=1.2)
    box_out   = dict(boxstyle='round,pad=0.25', facecolor='#d1fae5', edgecolor='#059669', linewidth=1.2)
    box_bram  = dict(boxstyle='round,pad=0.25', facecolor='#fce7f3', edgecolor='#db2777', linewidth=1.2)

    arrow  = dict(arrowstyle='->', color='#374151', lw=1.4)
    arrow2 = dict(arrowstyle='->', color='#6b7280', lw=1.0, ls='--')

    # Top-level label
    ax.text(5, 3.5, 'audio_gan_top  (Basys 3 — Artix-7)', fontsize=11, fontweight='bold',
            ha='center', va='center', bbox=box_top)

    # --- Inputs (left column) ---
    ax.text(0.5, 2.6, 'SW[3:0]\nLatent z', fontsize=7, ha='center', va='center', bbox=box_io)
    ax.text(0.5, 1.7, 'SW[6:4]\nTimbre', fontsize=7, ha='center', va='center', bbox=box_io)
    ax.text(0.5, 0.8, 'SW[15:14]\nPitch', fontsize=7, ha='center', va='center', bbox=box_io)

    # --- Core blocks (center) ---
    ax.text(3.2, 2.1, 'audio_waveform\n_generator\n4 → 16 → 64', fontsize=8,
            ha='center', va='center', bbox=box_style)
    ax.text(5.7, 2.1, 'Sample\nBuffer\n64 × 16b', fontsize=8,
            ha='center', va='center', bbox=box_style)
    ax.text(8.0, 2.8, 'pwm_dac\n8-bit PWM', fontsize=8,
            ha='center', va='center', bbox=box_style)
    ax.text(8.0, 1.3, 'uart_tx\n115200 bd', fontsize=8,
            ha='center', va='center', bbox=box_style)

    # BRAM
    ax.text(3.2, 0.4, 'BRAM\n8 timbres × 1,168\n= 9,344 weights', fontsize=6.5,
            ha='center', va='center', bbox=box_bram)

    # --- Outputs (right column) ---
    ax.text(9.7, 2.8, 'JA[0]\nAudio', fontsize=7, ha='center', va='center', bbox=box_out)
    ax.text(9.7, 1.3, 'USB\nUART', fontsize=7, ha='center', va='center', bbox=box_out)
    ax.text(9.7, 0.4, 'LED[15:0]\nStatus', fontsize=7, ha='center', va='center', bbox=box_out)

    # --- Arrows: inputs → generator ---
    ax.annotate('', xy=(2.1, 2.3), xytext=(1.1, 2.6), arrowprops=arrow)
    ax.annotate('', xy=(2.1, 2.0), xytext=(1.1, 1.7), arrowprops=arrow)

    # --- Arrows: generator → buffer → outputs ---
    ax.annotate('', xy=(4.8, 2.1), xytext=(4.3, 2.1), arrowprops=arrow)
    ax.annotate('', xy=(7.0, 2.7), xytext=(6.5, 2.3), arrowprops=arrow)
    ax.annotate('', xy=(7.0, 1.4), xytext=(6.5, 1.9), arrowprops=arrow)
    ax.annotate('', xy=(9.0, 2.8), xytext=(8.8, 2.8), arrowprops=arrow)
    ax.annotate('', xy=(9.0, 1.3), xytext=(8.8, 1.3), arrowprops=arrow)

    # --- Arrows: BRAM → generator ---
    ax.annotate('', xy=(3.2, 1.45), xytext=(3.2, 0.75), arrowprops=dict(arrowstyle='->', color='#db2777', lw=1.2))

    # --- Pitch → playback rate (dashed) ---
    ax.annotate('', xy=(6.8, 0.8), xytext=(1.1, 0.8), arrowprops=arrow2)
    ax.text(4.0, 0.95, 'playback rate select', fontsize=6, color='#6b7280', ha='center', style='italic')

    # --- FSM → LEDs (dashed) ---
    ax.annotate('', xy=(9.0, 0.4), xytext=(6.5, 1.5), arrowprops=arrow2)

    plt.tight_layout()
    path = os.path.join(OUT_DIR, 'block_diagram.png')
    fig.savefig(path, dpi=200, bbox_inches='tight', facecolor='white')
    plt.close()
    print(f"Saved: {path}")


# =============================================================================
# FIGURE 2: Waveform Comparison (Target vs Generated)
# =============================================================================
def draw_waveform_comparison():
    waveforms = get_waveform_data()
    sound_names = list(waveforms.keys())
    z_test = np.array([[0.5], [-0.3], [0.7], [-0.1]])

    fig, axes = plt.subplots(2, 4, figsize=(7.5, 3.5))
    axes = axes.flatten()
    x_axis = np.arange(Config.N_SAMPLES)

    for i, name in enumerate(sound_names):
        ax = axes[i]
        target = waveforms[name]

        # Train using the golden model's own method (longer for convergence)
        gan = AudioGAN(seed=42)
        np.random.seed(42 + i)
        gan.train(target, epochs=10001, print_every=9999)

        generated = gan.generator_forward(z_test).flatten()
        mse = np.mean((generated - target) ** 2)

        ax.plot(x_axis, target, 'b-', linewidth=1.2, alpha=0.8, label='Target')
        ax.plot(x_axis, generated, 'r--', linewidth=0.9, alpha=0.85, label='GAN')
        ax.set_title(f'{name} ({mse:.4f})', fontsize=7, fontweight='bold')
        ax.set_ylim(-0.05, 1.1)
        ax.set_xlim(0, 63)
        ax.set_xticks([0, 32, 63])
        ax.set_yticks([0, 0.5, 1.0])
        ax.tick_params(labelsize=6)
        ax.grid(True, alpha=0.2)

        if i == 0:
            ax.legend(fontsize=5, loc='lower right')

        print(f"  {name}: MSE = {mse:.6f}")

    fig.suptitle('Target vs GAN-Generated Waveforms (64 samples/period, Q8.8)',
                 fontsize=9, fontweight='bold', y=1.0)
    plt.tight_layout()
    path = os.path.join(OUT_DIR, 'waveform_compare.png')
    fig.savefig(path, dpi=200, bbox_inches='tight', facecolor='white')
    plt.close()
    print(f"Saved: {path}")


# =============================================================================
if __name__ == '__main__':
    print("=" * 50)
    print("Generating figures for LSI Contest summary")
    print("=" * 50)

    print("\n[1/2] Block diagram...")
    draw_block_diagram()

    print("\n[2/2] Waveform comparison (training 8 timbres)...")
    draw_waveform_comparison()

    print("\n" + "=" * 50)
    print(f"All figures saved to: {os.path.abspath(OUT_DIR)}")
    print("=" * 50)
