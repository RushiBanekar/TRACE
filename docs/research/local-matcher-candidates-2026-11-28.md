# Local matcher: one model + one benchmark, source-backed (2026-11-28)

Per parent direction: identify ONE pretrained local visual-retrieval model and ONE
relevant reference/benchmark dataset with exact license, size, Android feasibility and
task fit. No downloads, training, or builds performed. Scope anchored to the user's
own examples (bottle / sticker / consumer product), broader scope preserved.

## Model: DINOv2 ViT-S/14 (Meta, facebookresearch/dinov2)

- **License:** Apache 2.0, verified on the repo LICENSE page
  (https://github.com/facebookresearch/dinov2/blob/main/LICENSE). Redistribution and
  commercial use permitted - shippable inside the app. (MobileCLIP was considered and
  excluded: Apple's model license restricts it to scientific research use,
  https://github.com/apple/ml-mobileclip/blob/main/LICENSE_MODELS.)
- **Size / shape:** ViT-S/14, 12 blocks, embedding dim 384, patch 14
  (model card: https://github.com/facebookresearch/dinov2/blob/main/MODEL_CARD.md);
  ~21M parameters; fp16 export is 45 MB.
- **Android feasibility: proven, not theoretical.** The litert-community card
  (https://huggingface.co/litert-community/DINOv2-ViT-S14-LiteRT) documents the full
  ViT-S/14 forward pass running on the LiteRT (TFLite) GPU delegate on a Pixel 8a:
  864/864 nodes on GPU, ~8 ms, 45 MB fp16, fixed 448x448 input. Our use needs only a
  single embedding per tap, so latency is comfortable.
- **Task fit:** self-supervised features built for robust retrieval; k-NN / cosine
  matching over a reference set needs no training to start, and an abstention
  threshold maps directly onto the user's "abstain over confident wrong" rule. No
  text encoder required (unlike CLIP), so the footprint stays small.

## Benchmark/reference dataset: Products-10K (JD AI Research, ICPR 2020)

- **License:** the paper (arXiv:2008.10545) states the dataset "has already been
  available for non-commercial research and educational purposes." Verified at
  https://arxiv.org/abs/2008.10545. Fit: matcher validation and training research -
  we do NOT ship its images or derivatives in the app. Precise missing data: the
  Kaggle distribution page (kaggle.com/c/products-10k) has competition rules we
  could not fetch (page failed to load, JS error), so competition-specific terms are
  unverified beyond the paper's statement.
- **Size:** ~150,000 images, 10,000 SKU-level products, human-labeled by JD's expert
  team (each image checked by at least three experts, noise rate < 0.5%). Both clean
  in-shop photos and realistic customer photos per SKU.
- **Task fit:** fine-grained SKU-level recognition of everyday products across food,
  household commodities, healthcare, 3C, fashion - the same problem class as
  bottle/sticker/product identification. Customer photos (varied lighting, angles,
  complex backgrounds) mirror the user's real in-hand photo conditions, making it a
  genuine test of matcher quality rather than a clean-catalog test.
- **Limit, stated plainly:** coverage is JD.com e-commerce products; overlap with
  Indian-market products (e.g., Milton) is unknown and likely sparse. The dataset
  validates the matcher pipeline; recognition of the user's actual products still
  comes from user-supplied ground-truth references.

## Next step this enables (not started)

Convert the verified LiteRT DINOv2 ViT-S/14 to the app's embedding step, then run the
evaluation protocol in docs/research/local-matcher-validation-2026-11-28.md:
references = Products-10K subset + the user's own labeled photos; held-out user
photos (fresh conditions, worn stickers, lookalikes) for top-1 + abstention
precision/recall. No accuracy claim before measured numbers.
