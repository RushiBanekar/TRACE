# Nonfood reference-retrieval strategy (2026-11-28)

Bounded public research, no fetches beyond doc pages, no bulk collection.
Context evidence: docs/benchmarks/aug-eval-2026-11-28/ (visual-only score
cannot separate known/unknown for this model+catalog), refscaffold bottle
false-match, medicine/food flows as the existing disclosed-research pattern.

## The worn-bottle case decomposes into

1. Text lead from OCR (embossed "Milton") or barcode - the app already
   extracts these locally.
2. Candidate product pages generated FROM the text lead.
3. Visual comparison between the user's photo and candidate references.
The 18-food-reference gap is steps 2-3 for nonfood, not the embedding
model. A bigger local model does not fix missing references; a broad
prebuilt corpus has rights/coverage problems (below).

## Options, compared

A. TEXT-LED ON-DEMAND CANDIDATES + USER VISUAL CONFIRMATION
   Flow: OCR/barcode lead -> disclosed text research (existing on-tap,
   destination-named pattern) -> candidate product pages (Wikipedia brand
   background + official/brand product pages) -> candidate page images
   displayed IN-APP from source (ordinary web image loading, no storage)
   -> the USER confirms which candidate matches -> the confirmed pair
   (user's own photo + user-confirmed identity) may be saved as a
   personal-catalog reference.
   - Within existing authority for text research + image display + user
     confirmation. No photo upload, no third-party image storage, no
     automated identity claim. Serves the worn-bottle case directly.
   - Automated embedding comparison against fetched references stays
     gated on the per-item image-rights question (milton.in precedent) -
     scoped per item, not bulk.

B. PERSONAL CATALOG (user's own photos of own items)
   - Zero rights issues; matches HIS exact worn items. Optional "save
     this item" feature, not a chore. Candidates-not-verified labels
     still apply (one true cross-condition pair: top-1 at 0.6892).

C. BROAD PREBUILT NONFOOD CORPUS - not implementable now
   - Products-10K: non-commercial license, Kaggle terms unverified
     (docs/research/local-matcher-candidates-2026-11-28.md).
   - Open Icecat: an Open Content License exists
     (https://iceclog.com/open-content-license/, page located 2026-11-28;
     body not machine-read this pass - terms unread, no conclusion).
     Fair-use policy page also located. Follow-up read needed before any
     use; bulk collection currently disallowed regardless.
   - Even licensed, SKU coverage is bounded; "any object" is not
     achievable from any catalog. Bulk download needs its own approval.

D. ONLINE VISUAL SEARCH (photo upload + billing) - user-owned choice
   - Bing Visual Search: RETIRED 2025-08-11 (Microsoft Learn lifecycle
     notice) - removed from options.
   - Google Cloud Vision Web Detection: billing-required, $3.50/1000
     after the 1000/mo free tier; photo leaves device (existing
     lens-handoff research). TinEye API: paid per search. Google Lens:
     no official API. These remain a genuine user decision (billing +
     photo disclosure); nothing here enrolls or commits.

## Concrete next implementation step (within existing authority)

Nonfood text-led candidate flow in the existing research screen: when
barcode/food/medicine lookups miss and OCR yields brand/product text,
add official-site/brand candidate pages (via Wikipedia brand lookup,
already a disclosed destination) to the research result, display
candidate page images from source with attribution links, and let the
user confirm a match; a confirmed pair optionally saves to a personal
catalog (B). No automated visual identity claim, no photo upload, no
third-party image storage, no new destinations without the on-tap
consent text naming them. Automated per-item reference embedding (A-ii)
and any corpus/license route (C) and any paid online mode (D) remain
decisions.

---

## v2 corrections + automatic no-OCR routes (same evening)

Corrections to v1: candidate-generation/rights is NOT established as the
only gap - model capability is itself unmeasured for this use (the
augmentation diagnostic was same-source; larger/different models may
help; that is an open measurement). No categorical legal conclusions:
displaying remote images with attribution is not automatically cleared,
and a user-confirmed match does not clear the underlying content either.
Automated comparison is not inherently a user decision merely because it
uses references - the real splits are provider terms (researchable),
implementation feasibility, photo disclosure (user), spending (user).

### Automatic candidate generation that needs NO brand OCR

1. ON-DEVICE ZERO-SHOT CLASSIFICATION - documented, no-cost, private.
   litert-community/SigLIP2-base-patch16-224 (Hugging Face, LiteRT,
   Apache-2.0 per HF API, 2026-11-28): image-feature-extraction on
   device; zero-shot candidates come from scoring a supplied label
   vocabulary (categories, attributes, brands if present in vocab).
   - Corpus limit: the supplied vocabulary; no SKU-level grounding.
   - Needs: vision + TEXT towers (text-tower availability in the LiteRT
     packaging unverified), a weights download (approval), and its own
     measured evaluation - quality for this use is unproven.
   - No photo leaves the device; no account; no spending.
2. ON-DEVICE VLM - documented, no-cost, private, heavier.
   google/gemma-3n-E2B-it-litert-lm + LiteRT-LM Android quickstart
   (developers.google.com/edge/litert-lm/android): multimodal model can
   identify/describe objects without a separate OCR pipeline.
   - Limits: "gemma" license (not OSI; Gemma terms apply); HF repo is
     GATED (manual terms acceptance + account = user-owned step);
     multi-GB weights; device RAM/storage demands; parametric knowledge
     only (no grounding; hallucination risk; outputs stay candidates).
3. HOSTED NO-COST VISUAL SEARCH - none documented for general products:
   Bing Visual Search retired 2025-08-11 (Microsoft Learn); Google Lens
   has no official API; Cloud Vision Web Detection is billing-required;
   HF Inference API free tier needs an account (credentials, user-owned);
   free vision APIs that exist are domain-limited (iNaturalist nature,
   PlantNet plants) - wrong domain.

### What can actually be built under present resources/authority

No route delivers broad automatic SKU-level nonfood matching today under
present authority. Each candidate route has MULTIPLE open pieces
(technical, evidentiary and authority), not one.
- zero-shot on-device: measured evidence of quality + a weights-download
  approval (+ text-tower packaging check);
- on-device VLM: user account/terms acceptance + a large download;
- per-item reference embedding: provider-terms reading per source;
- paid web detection: the user's billing + photo-disclosure choice;
- Icecat/corpus: license terms unread + bulk approval.

---

## v3: SigLIP2 LiteRT packaging inspection (docs/metadata only, no weights)

Source: HF card + repo tree of litert-community/SigLIP2-base-patch16-224
(read 2026-11-28; Apache-2.0 per card frontmatter and HF API tags).

- Contents: ONE file, siglip2_base_224_fp16.tflite (185,437,744 bytes,
  fp16) - the IMAGE TOWER ONLY. There is no LiteRT text tower in this
  repo. The card itself instructs: precompute text-label embeddings with
  the SigLIP 2 text tower via open_clip (ViT-B-16-SigLIP2, prompt
  "This is a photo of {label}.") and dot-product on device.
- I/O: input [1,3,224,224] float32 NCHW, RGB normalized to [-1,1];
  output [1,768] float32, L2-normalized image embedding.
- Capability answer: it SCORES PREWRITTEN LABELS ONLY. It generates no
  description and no open-ended identification. Category/attribute/brand
  leads are possible only against a vocabulary written in advance
  (e.g. a bundled product-category/brand list); scoring at scan time is
  automatic and needs no per-scan manual input. Without a vocabulary it
  yields only an embedding (nearest-neighbor retrieval, no leads).
  Open-ended identification without any prewritten vocabulary is the
  VLM route (Gemma 3n), not this model.
- Integration design consequence: no tokenizer or text tower is needed
  on device - label embeddings are precomputed at development time
  (desktop PyTorch/open_clip, weights download) and bundled as a matrix;
  the device runs only the 185 MB image tower plus a dot product.
- Runtime compatibility: standard .tflite, card reports no Flex ops and
  zero banned ops on its Pixel 8a test. Classic TFLite numbers measured
  by the card itself (benchmark_model, Pixel 8a): CPU XNNPACK 4-thread
  312.9 ms; classic GPU delegate takes only 44/809 nodes and is SLOWER
  (963.6 ms) - the card's fast 13.7 ms figures come from LiteRT's own
  CompiledModel accelerator, which tflite_flutter does not use. Our
  plausible integration: CPU ~313 ms/scan on that class of device.
  Desktop (ai_edge_litert 2.4.1) load/inference is UNVERIFIED - needs
  the weights, deferred.
- Size/headroom: 185 MB fp16 (no int8 variant published); 224 px input
  (cheaper than DINOv2's 448); 768-dim output (per-model dim guard
  already in code).
- Corpus limit stands: leads come only from the prewritten vocabulary;
  no SKU grounding. Same augmentation/same-source diagnostics do NOT
  measure this route's identification quality - any next experiment
  needs a real decision it settles and a non-leaking design first.
