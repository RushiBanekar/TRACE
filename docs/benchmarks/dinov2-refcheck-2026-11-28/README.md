# First task-relevant retrieval check (2026-11-28)

Model/plumbing: docs/benchmarks/dinov2-smoke-2026-11-28/ (DINOv2 ViT-S/14 LiteRT,
SHA-256 c0697093316b777de2c79ed895f74c864136840309ecb2aab6f51cbe0c228e7f,
mean-pooled patch tokens, L2-normalized, sandbox CPU).

## References (clean licenses, downloaded one-by-one)
- chocobi_off_front.jpg: Open Food Facts product 4543112882783 (Chocobi Star Shaped
  Chocolate Biscuit, Tohato) front image. OFF product images are CC BY-SA per
  https://world.openfoodfacts.org/terms-of-use; attribution:
  https://world.openfoodfacts.org/product/4543112882783
- nutella_off_front.jpg: OFF product 3017620422003 (Nutella) front image, same license,
  https://world.openfoodfacts.org/product/3017620422003
- User photos are NOT committed (local only): snack image-e5685226.jpg
  (sha256 0f1c176a...), bottle image-a5a0633c.jpg (sha256 c0590fbd...).

## Measured cosine matrix (no tuning, one positive pair only)
                       user_snack  user_bottle  off_chocobi  off_nutella
  user_snack_photo        1.0000      0.5958       0.6892       0.4096
  user_bottle_photo       0.5958      1.0000       0.3373       0.2901
  off_chocobi_ref         0.6892      0.3373       1.0000       0.5903
  off_nutella_ref         0.4096      0.2901       0.5903       1.0000

## Interpretation (strictly bounded)
- The only same-product pair (user snack photo x OFF Chocobi ref, different photos in
  different conditions) scores 0.6892 - the highest non-self value in the matrix,
  above every negative for that query (nearest negative 0.5958, his own bottle photo).
- Margin is modest (~0.09). ONE positive pair is not an accuracy measurement and
  nothing was threshold-tuned. It shows the plumbing produces a correctly-ranked
  retrieval on this tiny sample, no more.
- Off_chocobi x off_nutella = 0.5903 shows studio pack shots cluster; negatives near
  the positive's range mean abstention thresholds need a real reference set and
  held-out queries before any claim.
- Bottle has NO positive reference: Commons search (bounded, 2026-11-28) found no
  Milton bottle image; brand-site image rights remain UNRESOLVED
  (docs/research/reference-rights-2026-11-28/). This is the precise data gap.

## What would strengthen the signal (not done)
- More per-product references (multiple angles) and many more negatives from the same
  category; user photos of the same products in new conditions as held-out queries.
- Pooling variants (CLS token, GeM, product-region crop) compared on that larger set.
