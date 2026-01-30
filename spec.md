To accomplish the goals of the **29th LSI Design Contest**, your team requires a unified specification that combines the official **GAN (Generative Adversarial Network)** requirements with the engineering strategies proven successful by past winners (who implemented VAEs).

Below is the **Comprehensive Project Specification** for your team. It integrates the mathematical "Golden Model" you must replicate, the hardware constraints you must navigate, and the optimization techniques required to win.

---

# **Project Specification: Hardware Implementation of GANs**
**Target:** 29th LSI Design Contest (Okinawa)
**Core Challenge:** Level 3 (Large Image Handling) or Level 4 (Advanced/Unlimited)

## **1. The Goal: Solving the "Diversity" Problem**
The contest documentation highlights a critical failure mode in simple HW-based GANs: **Mode Collapse**.
*   **The Issue:** When training on overlapping images (e.g., a "Cross" and a "Circle"), simple GANs fail to discern features, resulting in generated images where overlapping areas appear incorrectly as solid white blobs.
*   **The Requirement:** To achieve image diversity and solve this, your hardware **must support Batch Processing** of a large number of images simultaneously.

---

## **2. The "Golden Model" (Software Baseline)**
Your software team must build a MATLAB/Python reference model that achieves specific numerical targets before hardware coding begins.

### **A. Verification Target**
*   **Metric:** Binary Cross Entropy (BCE) Loss.
*   **Target Value:** **0.7168** (for a "Real Image" at Epoch 0).
*   **Input Data (Real Image):** A $3 \times 3$ Cross Pattern.
    *   Flattened Vector: `[0; 1; 0; 1; 1; 1; 0; 1; 0]`.

### **B. Network Architecture**
*   **Generator (G):** 2 Inputs (Noise) $\rightarrow$ 3 Hidden Units (ReLU) $\rightarrow$ 9 Outputs (Sigmoid).
*   **Discriminator (D):** 9 Inputs (Image) $\rightarrow$ 3 Hidden Units (ReLU) $\rightarrow$ 1 Output (Sigmoid).

### **C. Exact Weight Matrices (Initial Values)**
Your hardware initialization ROM must use these exact floating-point values to match the Golden Model.

**Discriminator Weights ($W_{d2}$): $3 \times 9$**
```text
-0.0809  0.0325 -0.1712  0.0319 -0.0030  0.1093  0.0077 -0.0007  0.0371
-0.2944 -0.0755 -0.0102  0.0313 -0.0165  0.1109 -0.1214  0.1533 -0.0226
 0.1438  0.1370 -0.0241 -0.0865  0.0628 -0.0864 -0.1114 -0.0770  0.1117
```
**Discriminator Output Weights ($W_{d3}$): $1 \times 3$**
```text
-0.1088  0.0033  0.0553
```
**Generator Weights ($W_{g2}$): $3 \times 2$**
```text
 0.0538  0.0862
 0.1834  0.0319
-0.2259 -0.1308
```
**Generator Output Weights ($W_{g3}$): $9 \times 3$**
```text
-0.0434 -0.0205  0.0489
 0.0343 -0.0124  0.1035
 0.3578  0.1490  0.0727
 0.2769  0.1409 -0.0303
-0.1350  0.1417  0.0294
 0.3035  0.0671 -0.0787
 0.0725 -0.1207  0.0888
-0.0063  0.0717 -0.1147
 0.0715  0.1630 -0.1069
```
*(Note: Initial biases are set to 0. Learning rate $\eta = 0.001$)*.

---

## **3. Hardware Implementation Strategy**
To succeed in Level 3 (Large Images), you cannot simply scale up the Golden Model—you will run out of FPGA resources (DSP/LUTs). You must apply these optimization techniques used by past winning teams.

### **A. Architecture: HW/SW Co-Design**
*   **Platform:** Xilinx Zynq-7000 (e.g., PYNQ-Z1/Z2, Zybo Z7-20).
*   **Processing System (PS/CPU):** Handles data loading, loss calculation, and latent space sampling (Python/C++).
*   **Programmable Logic (PL/FPGA):** Handles the heavy matrix multiplication and backpropagation (Verilog/HLS).
*   **Communication:** AXI4-Lite or AXI DMA for high-speed data transfer between PS and PL.

### **B. Resource Optimization Techniques**
1.  **ShiftCNN (Multiplication-less Logic):**
    *   *Concept:* Replace heavy DSP multipliers with **Bit-Shift and Add** operations.
    *   *Impact:* In previous contests, this reduced hardware resource usage significantly (e.g., only 44 DSPs used) while maintaining SSIM accuracy of ~0.33 compared to standard CNNs.
    *   *Implementation:* Quantize weights to powers of two. A weight $w$ becomes a shift instruction (e.g., `x << 2`).

2.  **BRAM & Sequential Processing:**
    *   *Concept:* Do not calculate the whole image at once. Use Block RAM (BRAM) to store intermediate feature maps and process the image in tiles or sequentially.
    *   *Impact:* Essential for "Large Image" support (Level 3) where a fully connected layer would exceed the board's wire/logic capacity.

3.  **Fixed-Point Arithmetic:**
    *   *Format:* Use **16-bit fixed-point** (e.g., 10-bit integer, 6-bit fraction) instead of 32-bit floating point.
    *   *Impact:* Reduces memory bandwidth by 50% and speeds up calculation without significant accuracy loss (91.5% accuracy maintained in arrhythmia detection tasks).

4.  **Look-Up Tables (LUTs) for Activation:**
    *   *Concept:* Do not calculate Sigmoid/Tanh using logic. Pre-calculate the values and store them in a ROM/LUT table.
    *   *Impact:* Drastically reduces latency for non-linear functions.

---

## **4. Unique Project Variants (Level 4 Candidates)**
To score high on "Novelty" (10 points), apply the GAN to a specific industrial use case rather than just generating random noise.

*   **Idea 1: Anomaly Detection (Visual Inspection):** Use the GAN to learn "normal" product images (e.g., screws, fabrics). The hardware generates a "perfect" version of an input image; if the difference between the Input and Generated image is high, it flags a defect.
*   **Idea 2: 3D Point Cloud Completion:** Use the hardware to input a partial 2D view and generate a "completed" 3D point cloud or object rotation view.
*   **Idea 3: Medical Signal Analysis:** Classify arrhythmia by generating/reconstructing ECG signals on the FPGA, providing real-time health monitoring.

---

## **5. Actionable Roadmap for the Team**

| Step | Task | Responsible Team | Reference |
| :--- | :--- | :--- | :--- |
| **1** | **Software Verification:** Build the MATLAB model using the matrices in Section 2C. Confirm BCE Loss = 0.7168. | Software Eng. | |
| **2** | **Quantization:** Convert the MATLAB weights to 16-bit Fixed Point and verify loss does not degrade significantly. | Software Eng. | |
| **3** | **RTL Coding (Base):** Implement the Generator (Forward path) in Verilog. Use a Finite State Machine (FSM) to control data flow. | Hardware Eng. | |
| **4** | **Optimization:** Replace multipliers with **Shift Operations** (ShiftCNN) and implement **Pipelining** for speed. | Hardware Eng. | |
| **5** | **Differentiation:** Implement the **Backward Processing** (Backpropagation) on-chip. Calculate derivatives for ReLU ($1$ if $>0$) and Sigmoid ($y(1-y)$). | Hardware Eng. | |
| **6** | **Integration:** Connect PL to PS using AXI4. Test with batch processing to ensure "O" and "+" symbols are distinct (solving the Diversity problem). | System Integrator | |