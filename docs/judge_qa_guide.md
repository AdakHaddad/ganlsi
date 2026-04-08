# Judge Q&A Cheat Sheet: Audio GAN Project

## Core Technical Questions

### Q: Why did you choose Q8.8 Fixed-Point precision? Is 8 bits enough for audio?
**Short Answer:** Yes, for synthesis tasks, Q8.8 (16-bit total) is the "Goldilocks" zone.
**Deep Dive:**
*   **Dynamic Range:** Q8.8 gives us a range of roughly -128 to +127 with a precision of 0.0039.
*   **Audio Quality:** Standard "CD Quality" is 16-bit. While our *fractional* precision is 8-bit, the perceptual quality for these simple waveforms (sine, square, saw) is very high.
*   **Hardware Fit:** FPGA DSP48 slices handle 18x25 bit multiplications natively. 16-bit fits perfectly into a single DSP slice without needing complex cascading, saving huge amounts of power and area.
*   **Verification:** We simulated this in Python. The Mean Squared Error (MSE) compared to floating-point was < 0.2%, which is inaudible for these timbres.

### Q: How do you handle "Aliasing" with your PWM output?
**Short Answer:** We use a high carrier frequency and an analog low-pass filter.
**Deep Dive:**
*   **Carrier Frequency:** Our PWM carrier runs at **390 kHz** (100 MHz / 256).
*   **Audio Bandwidth:** Our highest audio fundamental is 1 kHz.
*   **Filtering:** We use a simple RC Low-Pass filter on the PMOD output. The cutoff frequency is designed to kill the 390 kHz switching noise while letting the audio (up to ~15 kHz) pass through.
*   **Oversampling:** The effective sample rate is much higher than the audio frequency, pushing quantization noise up into the ultrasonic range where the filter removes it.

### Q: Why use a GAN (Neural Net) instead of a standard LUT or DDS (Direct Digital Synthesis)?
**Short Answer:** To demonstrate **generalization** and **latent space interpolation**.
**Deep Dive:**
*   **DDS/LUT:** A standard Direct Digital Synthesizer just plays back a recorded table. It cannot "morph" or "create" new variations.
*   **GAN:** Our generator takes a **latent vector** (input seed). By changing this vector, we can smoothly morph between sounds or generate variations of a sound (like a "brighter" or "duller" pluck) without storing every possible sample.
*   **The Point:** We are proving the *architecture*. Today it's audio; tomorrow it's generating sensor data for anomaly detection. A LUT can't do that; a Neural Network can.

### Q: Your logic utilization is very low (8.7%). Why use an FPGA? Why not a microcontroller?
**Short Answer:** Deterministic latency and parallelism.
**Deep Dive:**
*   **Parallelism:** Even though the utilization is low, the DSP operations happen in a strict, pipelined sequence.
*   **Timing:** An FPGA guarantees that the audio sample is ready exactly every $N$ clock cycles (12 $\mu$s). A microcontroller with interrupts (OS jitter) might glitch the audio.
*   **Scalability:** Because we only used 8.7%, we could scale this to 10 parallel voices (polyphony) on the same cheap chip. A microcontroller would choke on 10 parallel neural nets; the FPGA wouldn't break a sweat.

### Q: Did you train this on the FPGA?
**Short Answer:** The training was performed offline in Python; the FPGA performs the **Inference** (generation).
**Deep Dive:**
*   We trained the model in Python using PyTorch/NumPy to determine the optimal weights.
*   We exported these weights to `.mem` files.
*   The FPGA loads these weights into BRAM.
*   *Note:* Our architecture *does* support backpropagation (we have a `gan_backprop.v` module), but for this contest demo, we focused on optimizing the real-time generation path to minimize latency.

### Q: What is "Mode Collapse" and did you face it?
**Short Answer:** Mode collapse is when a GAN only produces one output type. We solved it using **Mini-Batch discrimination**.
**Deep Dive:**
*   During the offline training, we ensured the discriminator looked at a *batch* of samples, not just one. This forces the generator to maintain variety (diversity) in its outputs to fool the discriminator.
*   The result is that our 8 sound banks are distinct and don't "collapse" into a single noisy tone.

### Q: How did you measure the Power (0.12W)?
**Short Answer:** Using the Xilinx Vivado Power Analysis tool.
**Deep Dive:**
*   We ran a post-implementation power analysis.
*   **Static Power:** ~0.07W (baseline for the chip just being on).
*   **Dynamic Power:** ~0.05W (the actual switching of our logic).
*   Total = ~0.12W. This is incredibly low compared to even a Raspberry Pi (~2-3W).

## Key Definitions (In case they ask "What is X?")

*   **Latent Vector ($z$):** The random input noise (or user-controlled sliders) that the GAN "sculpts" into the final shape. It's like the "seed" for the creative process.
*   **ReLU (Rectified Linear Unit):** An activation function that turns negative numbers to zero. $f(x) = \max(0, x)$. In hardware, it's just a MUX that passes 0 if the sign bit is 1.
*   **Sigmoid:** An activation function that squashes numbers between 0 and 1. We implemented this using a Lookup Table (LUT) because calculating $e^{-x}$ is expensive in hardware.
*   **Epoch:** One full cycle of training through the dataset. We trained for 3,000 epochs.

## Troubleshooting / "What if..."

*   **If the demo produces no sound:** "The FPGA might be in reset. I will press the center button to reset the state machine." (Check pitch switches are not all zero).
*   **If the sound is distorted:** "The battery might be low, or the speaker volume is saturating. The waveform on the visualizer shows the clean digital output."
