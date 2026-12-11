# Local visual matcher - proper validation path (2026-11-28)

Context: user asked "are you sure the local model won't become that accurate?"
Honest answer: no basis to rule it out. The earlier prototype
(docs/benchmarks/refmatch-2026-11-28/) used a general-purpose model and a tiny,
non-representative reference set without a single Milton image. Its failure says
nothing about a task-appropriate matcher. No task-specific model has ever been
trained or evaluated here.

## What a genuine validation looks like

1. **Finite, user-relevant domain.** Local matching is plausible because the domain
   is small: the specific products/brands the user actually photographs (his Milton
   bottle and a handful of common brands to start), not "any product in the world."
   Scope list comes from the user.
2. **Reference corpus per brand.** Multiple genuine images per product: different
   angles, packaging variants, label states. Sources, in preference order:
   - user-provided ground-truth photos (clean, strongest - "Milton" labels stay
     user-supplied, never rediscovered output);
   - one-by-one inspection of public brand/retailer pages, respecting each site's
     terms (use rights for bulk reference collection are UNRESOLVED - a gap to
     resolve honestly, not to work around);
   - open datasets only if the license is verified compatible.
   No mass fetching or scraping.
3. **Matcher architecture.** Off-the-shelf embedding model (CLIP/DINOv2 class) with
   k-NN or lightweight metric learning over the reference corpus, plus an abstention
   threshold. Desktop-first to prove accuracy; on-device feasibility (TFLite) only
   after the numbers justify it.
4. **Evaluation protocol.** Held-out photos never used as references: the user's own
   new photos of the same objects in fresh conditions, worn/partial stickers, and
   lookalike products from other brands. Report top-1 accuracy AND abstention
   precision/recall. Threshold tuned on a validation split, never on a single
   known-labeled item.
5. **Success bar.** User's own rule: abstention over confident wrong answers, but
   useful most of the time - correct-or-abstain on the defined domain. Lens-level
   coverage is NOT the bar and is not promised.

## Concrete gaps to fill before any accuracy claim

1. Reference corpus: which brands/products are in scope (user decision), and the
   rights question for non-user-supplied reference images (UNRESOLVED).
2. Labeled held-out test photos: need the user to shoot the target objects over
   time in varied conditions; a handful exists today.
3. Only after 1-2: run the evaluation above and report measured numbers.

## Explicit non-goals

- No rerun of the same toy prototype setup.
- No accuracy or Lens-parity promises before measured results.
- No paid API, no photo upload, no model training at scale implied by this plan.
