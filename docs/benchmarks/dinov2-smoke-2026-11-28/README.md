# DINOv2 ViT-S/14 LiteRT smoke test (2026-11-28)

Purpose: execution/resource feasibility ONLY. No brand-accuracy claim.

## Verified artifact
- File: dinov2_s_fp16.tflite (tanh-GELU variant; card says keep this one for Mali GPUs)
- URL: https://huggingface.co/litert-community/DINOv2-ViT-S14-LiteRT/resolve/main/dinov2_s_fp16.tflite
- Card: https://huggingface.co/litert-community/DINOv2-ViT-S14-LiteRT
- Size: 44,893,248 bytes; SHA-256 c0697093316b777de2c79ed895f74c864136840309ecb2aab6f51cbe0c228e7f
  (matches HF x-linked-etag; local sha256sum confirmed identical after download)
- Upstream weights: facebookresearch/dinov2, Apache-2.0 (repo LICENSE verified)
- Conversion/card license: Apache-2.0 per card "License" section ("Converted with litert-torch")
- Precision: fp16 weights; input float32 [1,3,448,448] NCHW RGB, ImageNet mean/std
  (0.485/0.456/0.406, 0.229/0.224/0.225); output [1,1024,384] patch tokens (CLS dropped);
  retrieval embedding = mean-pooled tokens, L2-normalized (our choice, not card's)
- Runtime: ai-edge-litert 2.4.1 (pip), XNNPACK CPU accelerator, Python API per card's sample
- Device benchmarks quoted from the card, NOT our measurements: Pixel 8a Tensor G3 Android 16,
  LiteRT CompiledModel LITERT_CL ~8ms (GPU, 864/864 nodes); TFLite benchmark_model CPU
  XNNPACK 4 threads 1093.3ms. A browser run (LiteRT.js 2.5.3 WebGPU, M4 Max) measured 29.9ms
  p50 with max rel diff 2.1 vs CPU - cross-runtime numeric divergence to watch.
  User's phone is an OPPO (different SoC); no performance claim for it yet.

## Smoke results (this sandbox, CPU, 2026-11-28)
- Inputs: two existing local photos (snack pack image-e5685226.jpg, bottle image-a5a0633c.jpg)
  - different products; no photo used as both reference and query
- Output: tokens (1024, 384), all finite
- Latency: 0.61s per embedding on this box's CPU (XNNPACK)
- Peak RSS: 318 MB
- Determinism: cosine(same image twice) = 1.000000
- Cross-image cosine (snack vs bottle) = 0.5958 - plumbing sanity only, no accuracy meaning
- Script: smoke_dinov2.py

## Still open
- Relevant reference data for the user's actual products (his own labeled photos +
  per-site-rights-resolved brand images); Products-10K NOT downloaded (Kaggle terms
  unverified, size large, Indian-market coverage unknown).
- On-device performance on the user's OPPO - unmeasured.
- No app integration or build until the reference path is grounded.
