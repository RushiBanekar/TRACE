# Synthetic augmentation robustness + leave-one-product-out diagnostics (2026-11-28)

Bounded desktop diagnostic with cached resources only (18-product OFF
catalog, verified DINOv2 artifact, Python LiteRT). NOT held-out real-world
accuracy, NOT representative validation: every query is DERIVED from a
reference photo (crop 85%, rotate 12deg, JPEG q35, brightness 0.6), so
queries and references share source content - leakage is inherent and
stated. Effective catalog size is 18 products, not 72 images. No threshold
was selected or tuned. This can reject a weak approach; it cannot certify
real-world recognition.

## Results (aug_eval_results.json: full per-variant rows + per-product detail)

- Synthetic robustness: 72/72 top-1, no confusions. The pipeline is stable
  under crop/rotate/recompress/brightness on same-source content.
- Known own-product scores: min 0.8332, median 0.9752, max 0.9996.
- Leave-one-product-out (unknown simulation) top-1 scores: min 0.5643,
  median 0.7636, max 0.9186.
- OVERLAP: 14/72 unknown queries score above the lowest known score;
  11/72 known queries score below the highest unknown. No score threshold
  separates known from unknown even on this easy, leakage-friendly set.
- Calibration context from the real user photos (refscaffold): the
  cross-condition TRUE match (his snack photo x Chocobi ref) scored
  0.6892 - far below this synthetic same-source floor (0.8332) and below
  the unknown-simulation maximum (0.9186). Real cross-condition retrieval
  is materially harder than same-source augmentation suggests, and a
  fixed threshold would have rejected a true match while accepting
  synthetic unknowns.

## Consequences (unchanged, now measured on 18 products)

- Visual-only nearest neighbor cannot gate identity; the app's
  candidates-not-verified labels, conflict surfacing, and identifier
  evidence (barcode/OCR) in parallel stay load-bearing.
- Unknown rejection cannot come from a global score threshold; any future
  rejection signal needs its own measured validation on real held-out
  photos, which do not exist yet.
