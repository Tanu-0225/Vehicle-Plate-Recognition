# Vehicle Plate Recognition in MATLAB

**Project year: 2021 (Updated in 2025)**

A MATLAB application that detects a vehicle's number plate, separates its characters, and reads the text using template matching. Built with the Image Processing Toolbox for single-line plates.

https://github.com/user-attachments/assets/fa6a1463-82c0-48dc-a2e6-c4d2bb041bf3

The video shows a synthetic scene with matching-font templates. Real-photo results are reported below.

## High-level architecture

```mermaid
flowchart LR
    A[Vehicle image] --> B[Image preprocessing]
    B --> C[Plate detection]
    C --> D[Character segmentation]
    D --> E[Template matching]
    T[Character templates] --> E
    E --> F[Plate text]
```

The detector locates aligned character regions. The reader selects a character segmentation and matches normalized glyphs against labeled templates. The application displays intermediate images, character boxes, and the recognized text.

## Dataset

Evaluation uses the [OpenALPR benchmark](https://github.com/openalpr/benchmarks/tree/9790ed20d475be1e940a7e2a3f492a97c2ebed9b): **444 annotated images** from Europe, the US, and Brazil.

- **133 images** supply training templates and development data.
- **311 images** form the test set, using a fixed split with seed 42.
- Test transcriptions are used for scoring, not supplied to the reader.

The dataset is downloaded separately. The [split manifest](results/openalpr_split.csv) lists the image assignments.

## File structure

```text
.
├── PBL_No_Plate.m          # Main application and processing figures
├── detectPlate.m          # Plate localization
├── segmentCharacters.m    # Character extraction
├── findTextRows.m          # Group aligned characters
├── readPlate.m            # Whole-plate recognition
├── readLetter.m           # Individual glyph matching
├── normalizeCharacter.m   # Glyph sizing and alignment
├── loadCharacterTemplates.m # Load a reusable template model
├── createTemplates.m      # Build a model from labeled glyph images
├── createPlateTemplates.m # Build a model from annotated plate crops
├── demo_plate.m           # Self-contained synthetic demo
├── tests/                 # Functional tests and benchmark evaluation
└── results/               # Metrics, predictions, split manifest, and demo media
```

## How to run

**Requirements:** MATLAB and the Image Processing Toolbox. Validated with MATLAB R2025b. Clone this repository and open its root folder in MATLAB.

**Run the demo** without downloading data or a model:

```matlab
demo_plate
```

This generates templates, a synthetic scene, and a walkthrough in `demo-output/`. The expected plate text is `MH12AB3456`.

**Read your own image:** place labeled character images in a `templates/` folder, such as `A.png`, `B.png`, and `0.png`. Add variants with names such as `A_2.png`, then run:

```matlab
createTemplates('templates', 'NewTemplates.mat');
imageFile = 'car.jpg';
PBL_No_Plate
```

Use templates representative of your plate fonts. The application shows the processing stages and prints `Number plate: ...`.

**Run functional tests:**

```matlab
addpath('tests');
run_tests
```

**Reproduce the benchmark:** first download the dataset from your terminal:

```bash
git clone https://github.com/openalpr/benchmarks.git ../benchmarks
```

Then, from the project root in MATLAB:

```matlab
addpath('tests');
metrics = eval_openalpr('../benchmarks', 'benchmark-results');
```

## Results

Measured on the 311 real test images using MATLAB R2025b:

| Region | Test images | Plate detection | Correct character count | Exact full-plate text |
|---|---:|---:|---:|---:|
| Europe | 76 | 88.2% | 77.6% | 38.2% |
| US | 155 | 49.0% | 69.0% | 16.8% |
| Brazil | 80 | 61.3% | 95.0% | 40.0% |
| **Overall** | **311** | **61.7%** | **77.8%** | **28.0%** |

Detection requires bounding-box IoU ≥ 0.5. Character count is measured on known plate crops and does not verify every character boundary. Full-plate accuracy requires an exact text match after detection and includes every test image.

[Metrics](results/openalpr_metrics.csv) · [Per-image predictions](results/openalpr_predictions.csv)

All 33 synthetic functional checks pass. The system works best on clear, front-facing plates; blur, perspective, and unfamiliar fonts remain limitations. The benchmark does not measure false positives on plate-free scenes.
