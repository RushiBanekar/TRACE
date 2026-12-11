# Food reference-retrieval scaffold, first run (2026-11-28)

Code: refmatch.py (generic ReferenceSource/ReferenceIndex interface - any source
yielding (product_id, name, image_path, attribution); OFF is the first impl; non-food
sources plug into the same interface when their rights resolve). run_eval.py = eval.

## Reference set (bounded, license-clean)
18 products, images downloaded one-by-one from Open Food Facts (CC BY-SA per
world.openfoodfacts.org/terms-of-use; per-product attribution URLs in
index_manifest.json): 16 via OFF text search (12 chocolate biscuits, 4 chips) +
2 verified (Chocobi 4543112882783, Nutella 3017620422003). Coverage scope: a slice
of snack/biscuit foods ONLY - no claim of general food coverage. OFF search API was
rate-limited (503s) during collection; set kept small deliberately.

## Circularity disclosure
- The Chocobi reference was ADDED to the index because of the fixture-barcode lead
  (4543112882783). That barcode has NEVER been scanned from the user's photo; it is
  an unscanned identity lead from test/live_capture_fixture.dart.
- The OFF front image for that barcode VISIBLY matches the user's snack photo
  (side-by-side verified 2026-11-28: same Tohato Chocobi box art, branding, colors;
  his shot is angled with the top flap open; OFF shot is a studio front). Packaging
  match corroborates the lead but is not independent of it, since the barcode chose
  the reference.
- The RANKING itself is visual-only: no OCR or barcode text is used in embedding or
  ranking, so query ranking is not circular. No OCR was run on the user's photo for
  this test at all.

## Measured results (DINOv2 ViT-S/14 LiteRT, mean-pooled, sandbox CPU)
- LOO nearest-OTHER-product similarity: min 0.579, median 0.779, max 0.919.
  Different products' pack shots are often very similar in this embedding space.
- QUERY user_snack (real-condition photo): Chocobi #1 (0.6750), next 0.6114, margin
  0.0636. Correct top-1 on this single sample.
- QUERY user_bottle (non-food, out of catalog): top hit 0.6160 (Gullon wafer) with a
  LARGE margin (0.2072) - a confident-looking WRONG candidate. See
  strip_user_bottle.jpg: visually dissimilar, geometry alone cannot reject it.

## Honest findings (no accuracy claim)
1. Cross-condition same-product similarity (0.675) sits BELOW the median
   studio-vs-studio cross-product similarity (0.779) in THIS sample. The
   thresholds/margins tested here inadequately separate these examples; the
   sample is too small to establish whether ANY global threshold could work.
   Per-query ranking was right in the snack case and wrong in the bottle case.
2. Margin does not imply correctness: the wrong bottle match had the largest margin.
   No cosine-to-percent mapping is used or implied anywhere.
3. Visual-only retrieval misfires on out-of-catalog queries. The app-level gates
   (barcode/OCR text evidence first, candidates-not-verified labels, abstention)
   remain load-bearing; visual ranking is one signal, reported in parallel with
   identity leads, conflicts flagged (run_eval.py prints CONFLICT-WITH-LEAD).
4. One correct single-sample top-1 establishes nothing about accuracy. A real number
   needs: more references per product (multiple angles), many same-category
   negatives, and held-out real-condition queries. Calibration vs held-out split
   exists in the harness design; current set is too small to split meaningfully.

## Visual proof
strip_user_snack.jpg (query + top-3), strip_user_bottle.jpg (failure mode).
User photos are not committed; they are local-only inputs.

## OFF collection pause (2026-11-28)
During reference collection, world.openfoodfacts.org returned HTTP 503
(Service Temporarily Unavailable) on repeated category/search API calls
(category endpoint and two of four search terms; retries with 3-9s backoff
still 503). Collection STOPPED at 18 products: no growth, no retry loops, no
circumvention (no endpoint cycling, no header tricks). Collection resumes only
if a documented OFF policy/reset permits. The 18-image set is preserved with
its manifest; the app scaffold consumes only this cached corpus.
