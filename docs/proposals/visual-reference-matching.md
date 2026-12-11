# Proposal: region-specific visual reference matching (v0.4 scope candidate)

Status: proposal for parent/user decision. No experiments run for this
document; builds on the measured negative result in
docs/benchmarks/refmatch-2026-11-28/ (whole-image embeddings + toy catalog
cannot establish brands) and the corpus finding (bounded Commons search
found no Milton/Cello references; not a universal absence).

## What the user asked for

When text is worn away, compare the remaining visual evidence (sticker
shape, color, layout, bottle form) against reference images of brand
logos/packaging, show candidate matches with their reference images and a
match score, and abstain honestly when nothing fits. Runs in PARALLEL with
OCR, not as a fallback; the report shows where signals agree or conflict.

## Why region-specific (not whole-image)

The prototype measured that whole-image embeddings rank by scene and
object category (red flask ~= red flask, 0.65 cosine, wrong brand;
positive control failed). Brand signal lives in the sticker/logo region.
So the region is the unit of comparison:

1. The user frames the region (drag a box over the sticker/logo), or
   accepts an auto-suggested crop. Framing is explicit user intent, which
   also keeps the comparison honest: they point at what should be matched.
2. Only that region is embedded and compared.

## Reference sources, in priority order (all legitimately accessible)

A. USER-BUILT PERSONAL CATALOG (primary, no licensing, no network)
   The user photographs his own products (or picks existing photos) and
   labels them ("Milton", "Cello"). The app crops/uses the framed region
   as the reference. This exactly covers his real use case - matching his
   belongings and things like them - with zero licensing exposure and zero
   data leaving the phone. A user with several Milton products builds a
   Milton reference set from his own shelf.

B. LINKED OFFICIAL REFERENCES (secondary, per-site terms verified)
   For brands beyond his own items: official brand product pages or press
   assets. The app stores the source URL and FOLLOWS THE LINK for display;
   images are not redistributed inside the app package. Any fetch of a
   reference image is an INBOUND download from a named destination shown
   in the consent copy (same pattern as Open Food Facts / Wikipedia
   today). Each site's terms are verified before its assets are used, and
   sites that forbid it are link-only. Photo never flows out - the
   embedding is computed on-device; only reference images flow in.

C. FREE ARCHIVES (opportunistic)
   Wikimedia Commons and similar, where a bounded search finds usable
   files (Tupperware, Borosil-logo exist; Milton/Cello not found in the
   bounded search). License recorded per file, as in the prototype.

Explicitly out: scraping marketplaces, bundling non-free brand assets in
the APK, fabricating a "world brand catalog". The catalog is finite and
its size is shown in the UI ("comparing against N references across M
brands").

## Matching and scoring, honestly bounded

- Region embedding model: chosen and validated before shipping (the
  prototype's whole-image ImageNet setup is already ruled out by
  measurement). Model must run on-device; size budget like the OCR models.
- Output: up to 3 candidates, each WITH its reference image, the matched
  region, and the raw similarity number labeled "visual similarity, not a
  probability of brand correctness". Below a validated threshold: explicit
  "no confident visual match" state. Never a forced top-1.
- Parallel-signal rule: the visual section never borrows strength from
  OCR. The report shows agreement ("OCR read MILTON and visual top
  candidate is your Milton reference") and conflict explicitly as separate
  evidence lines.

## Validation protocol BEFORE the feature can ship

1. Assemble a real validation set: >= 20 labeled region/query pairs from
   the user's own photos and linked references, including lookalike
   distractors and at least 5 true unknowns.
2. Measure: top-1 brand accuracy, false-accept rate on unknowns at
   candidate thresholds.
3. Pick the threshold from those measurements; record both rates in the
   benchmark doc.
4. Ship only if false-accept on unknowns is low enough that "no confident
   match" is the common answer for off-catalog items; otherwise keep the
   section hidden and say why. A single known-labeled bottle (what we have
   today) is not a validation set.

## Data flow and cost per route (nothing conflated)

| route | what leaves the phone | cost | needs user choice? |
|---|---|---|---|
| personal catalog (A) | nothing | free | no |
| linked official refs (B) | nothing out; reference images flow IN from named sites (consent copy lists them) | free | yes, per-destination consent like existing research taps |
| free archives (C) | nothing out; same inbound pattern | free | covered by existing research consent if destinations named |
| Gemini photo mode (separate, still pending) | THE PHOTO ITSELF goes to Google with his own billed key | ~$0.03/report illustrative | yes - separate pending decision, unrelated to A-C |

Routes A-C are keyless and involve no photo upload, no account, no spend.
They are independent of the pending Gemini decision and do not substitute
for it: A-C answer "does this match references we have"; Gemini answers
open-world visual questions. Neither guarantees correct identification.

## Evidence limits to state in-product

- Matches are only as good as the catalog: small, personal, finite.
- Shape+color similarity is circumstantial evidence, never identity proof
  (measured: red flask ~= red flask at 0.65 across brands).
- Worn-region matching can rank candidates; it cannot certify
  authenticity, same as the barcode caveat today.

## Open questions that need decisions (not experiments)

1. Scope confirmation: personal catalog (A) first, linked references (B)
   only after per-site terms checks - confirm this ordering.
2. Consent: extend research-tap consent to name reference-fetch
   destinations (B/C) - same pattern as today's destination list.
3. Validation bar: agree the false-accept threshold that gates shipping.
