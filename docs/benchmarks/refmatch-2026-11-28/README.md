# Visual reference-matching prototype - measured results, 2026-11-28

Question (from the user): when text is worn away, can the app identify a
product by comparing shape/color/layout of what remains (e.g. the worn
circular red sticker on his steel bottle) against reference logos/packaging
of tableware brands, with candidate matches and a similarity score?

This directory preserves a bounded local prototype and its measured
outcome. Prototype is an engineering experiment, NOT shipping scope.

## Setup (leakage controls)

- Embedding: MobileNetV3-Small (torchvision, ImageNet weights), avgpool
  feature vector, cosine similarity. torch 2.14.1+cpu, sandbox CPU.
- A-priori abstain threshold 0.30, fixed BEFORE results were seen. No
  threshold was tuned on the user's bottle (single known-labeled item is
  not a validation set anyway - see results for why this matters).
- Catalog: 5 reference images, 4 brand/object entries, all from Wikimedia
  Commons with license verified per file via the Commons API (extmetadata):

  | file | entry | license | source title |
  |---|---|---|---|
  | catalog/tupperware_pp.jpg | Tupperware | CC BY-SA 3.0 es | Tupperware-PP.jpg |
  | catalog/tupperware_containers.jpg | Tupperware | CC BY-SA 3.0 | Tupperware plastic containers.jpeg |
  | catalog/borosil_logo.png | Borosil (logo) | Public domain | Borosil Logo.svg |
  | catalog/thermos_termoverken.jpg | Termoverken flask | CC BY-SA 4.0 | Thermos flask Termoverken.jpg |
  | catalog/vacuum_flasks.jpg | vacuum flasks (generic) | CC BY-SA 3.0 | Vacuum flask collection in Langewiesen.JPG |

- Bounded Commons search (2026-11-28, a handful of brand queries) found no
  usable Milton or Cello reference; this establishes only that THIS bounded
  search found none, not that none exist anywhere or that legitimate
  sources (official sites, user photographs, other free archives) are
  unavailable. Milton and Cello are absent from this toy catalog - which
  also guaranteed no correct Milton retrieval here.
- No leakage: the user's photo and its crops are queries only, never
  catalog references. The "Milton" label is user-provided ground truth,
  never model output.
- Queries: user's bottle (full + label crop; bytes identical to
  inputs/bottle_1280.jpg and inputs/bottle_label_crop.jpg in the sibling
  ocr-2026-11-28 record, sha256 recorded there), user's snack box, and a
  HELD-OUT Tupperware photo (CC BY-SA 4.0, Mulberries in Tupperware
  bowl.jpg) as positive control - a catalog-brand item NOT in the catalog.

## Measured results (results.log, contact_sheet.png)

| query | top-1 candidate | score | correct brand retrieved? |
|---|---|---|---|
| user bottle full | Termoverken flask | 0.650 | no (Milton not in catalog) |
| user bottle label crop | Termoverken flask | 0.680 | no |
| snack box (unknown) | vacuum flask collection | 0.543 | n/a (no true brand) |
| holdout Tupperware bowl | vacuum flask collection | 0.428 | NO - positive control FAILED |

## Scope warning (read before interpreting)

This was NOT a representative brand-matching benchmark: five references
mix containers, a logo, and a shop interior; no Milton bottle reference
existed; the Tupperware holdout looks unlike either Tupperware reference.
What it demonstrates is narrow: THIS whole-image retrieval setup with
THIS tiny mismatched catalog cannot establish brands. It says nothing
about whether region-specific retrieval with proper per-brand references
can work. Its lasting value is negative evidence against shipping raw
whole-image similarity scores, plus the corpus-difficulty signal.

## What the measurements show

1. The embedding keys on object category and color, not brand. The user's
   bottle matched a red flask reference (0.650) because both are red
   flasks. The user's exact hypothesis - "circular and red, match similar
   stickers" - retrieves lookalikes, not the brand.
2. The a-priori threshold is useless as a brand gate: every false match
   (0.543-0.680) scores ABOVE the positive control's correct-brand score
   (0.343 for the actual Tupperware reference, ranked 3rd). No threshold
   separates correct from incorrect on these data. Abstention logic would
   need a real validation set and a better embedding; it cannot be eyeballed.
3. The positive control failing is the decisive measurement: whole-image
   ImageNet embeddings do not retrieve even a catalog brand reliably.
4. Object-level similarity itself works (bottle->flasks, box->non-flask
   ranking was still wrong for snack, showing even that is shaky).

## Honest remaining paths (no universal claims)

- Region-limited matching (user frames just the sticker/logo) plus a
  fine-grained or logo-trained embedding is the standard next step; it is
  untested here and still corpus-blocked for Indian brands (no free
  Milton/Cello references found).
- User-built personal catalog: the user photographs his own products as
  references. No licensing problem, and for "which of MY brands does this
  resemble" it can work even with weak embeddings. Does not generalize to
  arbitrary unknown products. Untested here.
- Web-scale visual identification (the Gemini opt-in, undecided) does not
  need a local corpus. NOT asserted as the only option; it is the only
  one of these three that covers arbitrary brands without corpus work.
- In-app architecture consequence (parallel signals): visual similarity,
  when shipped in any form, must show candidates WITH their reference
  images and raw similarity, abstain below a validated threshold, and
  never present shape+color agreement as brand identification.

## Reproduce

```
pip install torch torchvision (cpu index)
python3 prototype.py   # from this directory; catalog/, queries/ preserved
```
User-photo query bytes: see ../ocr-2026-11-28/README.md for sha256.
