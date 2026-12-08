# GhostCode Intent Classifier (~300k parameters)

This subrepository contains the trained weights of a small Multi-Layer Perceptron (MLP) designed to classify user intent for a Roblox Luau coding assistant (GhostCode).

## Purpose

The model takes a short user message and predicts one of 8 intent classes. This allows the AI system to quickly decide how to respond:

| Class ID | Class Name         | Meaning                                      |
|----------|--------------------|----------------------------------------------|
| 0        | `gerar_codigo`     | User wants code to be generated              |
| 1        | `explicar_codigo`  | User wants an explanation of code/concepts   |
| 2        | `corrigir_erro`    | User is reporting a bug / needs a fix        |
| 3        | `otimizar`         | User wants performance improvements          |
| 4        | `conceitos`        | User is asking about a Roblox/Luau concept   |
| 5        | `exemplo`          | User is asking for a practical example       |
| 6        | `conversa`         | Casual conversation / greeting               |
| 7        | `ensinar`          | User is teaching the AI new information      |

## Architecture

```
Input (256) → Dense(512) + ReLU → Dense(384) + ReLU → Dense(8)
```

- **Total parameters**: 331,656
- **Input dimension**: 256 (bag-of-words + residual hashing features)
- **Activation**: ReLU on hidden layers
- **Output**: Raw logits (use argmax or softmax to get the predicted class)

### Parameter breakdown

| Layer    | Weight Shape | Weights   | Biases | Total    |
|----------|--------------|-----------|--------|----------|
| layer_1  | (512, 256)   | 131,072   | 512    | 131,584  |
| layer_2  | (384, 512)   | 196,608   | 384    | 196,992  |
| layer_3  | (8, 384)     | 3,072     | 8      | 3,080    |
| **Total**|              |           |        | **331,656** |

## Files

| File                      | Description                                      |
|---------------------------|--------------------------------------------------|
| `metadata.json`           | Model configuration, shapes and class names      |
| `vocab.json`              | Fixed vocabulary used for feature extraction     |
| `layer_1_weights.bin`     | Float32 weights of the first dense layer         |
| `layer_1_biases.bin`      | Float32 biases of the first dense layer          |
| `layer_2_weights.bin`     | Float32 weights of the second dense layer        |
| `layer_2_biases.bin`      | Float32 biases of the second dense layer         |
| `layer_3_weights.bin`     | Float32 weights of the output layer              |
| `layer_3_biases.bin`      | Float32 biases of the output layer               |
| `*_biases.json`           | Human-readable version of the bias vectors       |

All `.bin` files are raw little-endian `float32` arrays (no header).

## Feature Extraction

The model expects a 256-dimensional feature vector built as follows:

1. Normalize the text (lowercase + basic accent removal).
2. Set the first ~180 dimensions using a fixed bag-of-words over the vocabulary in `vocab.json`.
3. Fill the remaining dimensions with a simple MD5-based residual hash of the tokens.
4. L2-normalize the resulting vector.

**Important**: The exact same feature extraction logic must be used at inference time (in Luau) otherwise the predictions will be meaningless.

## Training

- Initialization: Xavier/Glorot
- Optimizer: Adam
- Dataset: Synthetic Portuguese examples focused on Roblox/Luau programming intents
- Final training accuracy on the synthetic set: 100%

This model is intended as a lightweight starting point. It can be further fine-tuned with real user messages collected inside the game.

## Usage (high-level)

1. Download the `.bin` files + `metadata.json` + `vocab.json` (e.g. from GitHub raw URLs via `HttpService`).
2. Load the weight and bias buffers into memory.
3. Convert the user message into a 256-dim feature vector using the same method described above.
4. Run a standard MLP forward pass (matrix multiplies + ReLU).
5. Take `argmax` over the 8 logits to obtain the 
... 
