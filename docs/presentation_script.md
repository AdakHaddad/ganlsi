# Presentation Script: Real-Time Neural Audio Synthesis

**Goal:** Deliver a confident, high-energy presentation that emphasizes **novelty**, **performance**, and **industrial application**.

**Time Limit:** Typically 7-10 minutes. Speak clearly and refrain from reading the slides.

---

## Slide 1: Title Slide
**"Good morning/afternoon. I am [Name], and today I am presenting 'Real-Time Neural Audio Synthesis on FPGA'."**

*   **Hook:** "We often hear about Generative AI requiring massive data centers and kilowatts of power. Today, I will show you a Neural Network that composes audio in real-time... running on a board that uses less power than a lightbulb."

## Slide 2: Project Overview
**"Let's look at the challenge we solved."**

*   **The Problem:** Running modern Generative Adversarial Networks (GANs) usually requires heavy GPUs. For real-time audio, latency is critical—you can't wait 50ms for the next sound.
*   **Our Solution:** We built a fully custom, hand-coded Verilog engine on a basic Basys 3 FPGA.
*   **The Result:** 
    *   **0.12 Watts** of power.
    *   **12 Microseconds** latency.
    *   That's 2,900 times more efficient than a GPU implementation.

## Slide 3: Motivation - Why Edge GAN?
**"Why move GANs to the 'Edge'?"**

*   **Privacy:** In medical or industrial settings, you don't want to send sensitive sensor data to the cloud. Our FPGA processes everything locally.
*   **Latency:** Cloud AI has network lag. Our system responds in microseconds.
*   **Reliability:** It works without internet.
*   **Key Takeaway:** This isn't just a tech demo; it's a prototype for privacy-preserving, autonomous AI.

## Slide 4: One Architecture, Two Domains
**"The true power of this architecture is its versatility."**

*   **Concept:** We use the exact same Neural Network topology—4 inputs, 16 hidden neurons, 64 outputs—for two completely different tasks.
*   **Visual:** It can generate 8x8 pixel art sprites.
*   **Audio:** By simply changing the weights, the *same hardware* generates 64-sample audio waveforms.
*   **Significance:** This proves our design is a general-purpose generative engine, not a hard-coded music box.

## Slide 5: FPGA Implementation Details
**"How did we squeeze a Neural Network into a \$150 chip?"**

*   **Precision:** We used **Q8.8 Fixed-Point arithmetic**. 8 bits for the integer, 8 bits for the fraction. This balances audio quality with hardware size.
*   **Optimization:** We use a **Sequential MAC (Multiply-Accumulate)** architecture. Instead of using thousands of multipliers, we reuse a small number of DSP slices very efficiently.
*   **Smart Activations:** 
    *   **ReLU** is just a sign-bit check (essentially free).
    *   **Sigmoid** uses a shared Lookup Table (LUT) that all neurons take turns accessing.
*   **Zero Config Time:** Switching sounds is instant because we just point to a different memory address in BRAM.

## Slide 6: Audio Output Path
**"How do we turn numbers into sound?"**

*   **The Chain:** The Neural Network outputs 64 numbers. We feed these into a custom **PWM DAC** running at 390 kHz.
*   **Analog Filter:** A simple RC circuit smooths those pulses into an analog voltage.
*   **Interactivity:** The user can switch instruments (timbre) and pitch in real-time using the switches on the board.
*   **Visualization:** Simultaneously, we stream the data over UART to a PC so you can *see* the waveform while you *hear* it.

## Slide 7: Golden Model Validation
**"Does it actually work as intended?"**

*   **Verification:** We built a "Golden Model" in Python using NumPy to calculate exactly what the math *should* be.
*   **Accuracy:** We compared the FPGA's output bit-by-bit against the Python model. The error is **less than 0.2%**.
*   **Chart:** As you can see in the graph, the FPGA output (in orange) overlaps almost perfectly with the ideal target (in blue).

## Slide 8: Results - Resource Utilization
**"This is the most surprising slide."**

*   **Tiny Footprint:** We used only **8.7%** of the FPGA's logic cells (LUTs).
*   **DSP Usage:** We used **42%** of the DSP slices, which shows we are doing heavy math, but efficiently.
*   **Headroom:** This leaves over 90% of the chip free! You could easily integrate this neural audio engine into a larger game or processor system on the same chip.

## Slide 9: Competitive Position
**"Where do we stand?"**

*   **Comparison:** 
    *   **WaveGAN (GPU):** Consumes 350 Watts, high latency.
    *   **This Work:** Consumes 0.12 Watts, microsecond latency.
*   **Advantage:** We are not trying to beat a GPU at generating a symphony. We are beating it at *efficiency* and *real-time response*. We are the first to do this on an entry-level FPGA.

## Slide 10: Industrial Applications
**"Beyond music, where is this used?"**

*   **Hearing Aids:** Generating comfort tones or masking sounds inside the ear device (requires ultra-low power).
*   **Industrial IoT:** Smart alarms that adapt their tone based on background noise levels.
*   **Sonar:** Generating reference chirps for underwater vehicles where battery life is critical.

## Slide 11: Conclusion
**"To summarize:"**

1.  We built a **Neural Network you can hear**.
2.  It runs on **milliwatts** of power.
3.  It proves that **Generative AI belongs on the Edge**.

**"Thank you. I am ready for your questions."**
