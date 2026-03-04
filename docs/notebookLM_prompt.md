# NotebookLM Slide Generation Prompt

## Instructions for NotebookLM

Upload this file along with `golden_model_presentation.md` to NotebookLM, then use this prompt:

---

## PROMPT TO COPY:

```
Create a professional presentation (15 slides) for the 29th LSI Design Contest based on the uploaded golden model documentation.

Structure:
1. Title slide with project name and contest info
2. What is a GAN? (simple explanation with diagram)
3. Our GAN Architecture (Generator and Discriminator structure)
4. Target Image (3x3 Cross Pattern visualization)
5. Initial Weight Values (tables from specification)
6. Activation Functions (ReLU and Sigmoid with formulas)
7. Loss Function (BCE formula and target value 0.7168)
8. Forward Pass Calculation (step-by-step math)
9. MATLAB Results (placeholder for screenshot)
10. Python Results (placeholder for screenshot)
11. Training Demo (placeholder for screenshot)
12. Training Progress (loss table over epochs)
13. Fixed-Point Preview (Q6.10 format for hardware)
14. Verification Summary (checklist table)
15. Conclusion and Next Steps

Design requirements:
- Clean, professional look suitable for academic contest
- Use tables for data presentation
- Include formulas where applicable
- Add placeholder boxes labeled "[INSERT SCREENSHOT]" for slides 9, 10, 11
- Color scheme: Blue/white professional
- Include slide numbers

Key values to emphasize:
- BCE Target: 0.7168
- BCE Actual: 0.7021
- Discriminator output: y = 0.4955
- Total weights: 63
- Image size: 3x3 (9 pixels)
```

---

## ALTERNATIVE SHORTER PROMPT:

```
Generate a 15-slide presentation from this GAN Golden Model documentation for the 29th LSI Design Contest.

Include:
- GAN concept explanation
- Architecture diagrams
- Weight values from spec
- Forward pass calculation
- BCE loss verification (target 0.7168, actual 0.7021)
- Training convergence data
- Screenshot placeholders for MATLAB/Python results

Style: Professional academic presentation with blue theme.
```

---

## FILES TO UPLOAD TO NOTEBOOKLM:

1. `golden_model_presentation.md` (main content)
2. `gan_golden_model.py` (for code reference)
3. `gan_golden_model.m` (for MATLAB reference)

---

## AFTER NOTEBOOKLM GENERATES SLIDES:

Take these screenshots and insert them:

### Slide 9 - MATLAB Results:
```bash
# Run in MATLAB or Octave:
cd C:\Users\LENOVO\Documents\ganlsi
gan_golden_model
```
Screenshot the output showing BCE Loss = 0.7021

### Slide 10 - Python Results:
```bash
cd C:\Users\LENOVO\Documents\ganlsi\src\python
python gan_golden_model.py
```
Screenshot the verification output

### Slide 11 - Training Demo:
```bash
cd C:\Users\LENOVO\Documents\ganlsi\src\python
python gan_presentation_demo.py
```
Screenshot showing training progress table and generated pattern
