# Visual-search handoff routes (2026-11-28)

User asked (WhatsApp, 2026-11-28 15:18) whether, instead of a paid API, we can send a
selected photo to "the Google scanner" (Google Lens or similar) for accurate results.
Research only - no uploads, accounts, or billing changes were made. Revised same day
after review: Option A redesigned to use only documented behavior; universal claims
replaced with bounded ones; Cloud Vision pricing verified against the official page.

## Findings

### 1. Google Lens: no documented public API found as of 2026-11-28
- Officially supported Lens flows are user-facing only: upload/drag-drop/URL on
  google.com, and Chrome's "Search with Google Lens".
  Source: https://support.google.com/websearch/answer/1325808
- Secondary check (2026-11): no documented, public Lens API found; Google's closest
  official product is Cloud Vision. https://www.getascraper.com/blog/google-lens-api-alternatives
- Consequence (bounded): we found no documented way to pass a photo into Lens
  silently or to pull Lens results back into another app programmatically.
- Android intent tricks aimed at the Google app's Lens activity are undocumented,
  unsupported, and can break without notice; we will NOT use them.
  (No official answer exists:
  https://stackoverflow.com/questions/66352085/intent-for-sharing-image-to-google-lens)
- Scraper-based "Lens APIs" and chrome-lens-py ride undocumented endpoints; excluded.

### 2. Google Cloud Vision API - Web Detection (official, programmatic)
- Returns JSON: web entities, full/partial/similar matching images with URLs, so
  results can be imported into our report.
  https://cloud.google.com/vision/docs/detecting-web
- Pricing, verified 2026-11-28 on https://cloud.google.com/vision/pricing:
  unit = one feature applied to one image. Web Detection: first 1,000 units per month
  $0.00; 1,000 units and above $3.50 per 1,000 units (standard column; the final
  1,000-unit block is prorated).
- Setup requires a Google Cloud project with a linked billing account, per the
  official setup page ("Enable billing" step):
  https://cloud.google.com/vision/docs/setup
  So even staying inside the free tier requires the user's billing-enabled project.
- Scope limit: Web Detection gives candidate matches/entities; it does NOT by itself
  deliver source-verified ingredients, current prices or news. Those stay on the
  existing keyless path (Open Food Facts, Wikipedia, Google News RSS) and would need
  the identified product to be confirmed first.

### 3. ML Kit is NOT web-scale Lens
- On-device, keyless: barcode, text, face detection, image labeling (400+ generic
  labels), translation, language ID. It cannot match a product against web references.
  https://developers.google.com/ml-kit/vision/image-labeling/android
- Already integrated (barcode/OCR/translation in v0.3.0).

### 4. Bing Visual Search API - retired 2025-08-11, dead end
- https://learn.microsoft.com/en-us/lifecycle/announcements/bing-search-api-retirement

### 5. TinEye API - official commercial reverse-image search
- REST/JSON, direct image upload, 85.3B-image index, prepaid search bundles (not a
  subscription; bundles expire 2 years after purchase), card required.
  https://services.tineye.com/TinEyeAPI
- Finds where an image appears on the web; weaker at semantic "what product is this"
  than Lens. Paid alternative if the user prefers it over Google.

### 6. Open-source local matching - unchanged
- Local embedding matching needs a reference corpus; our prototype was not accurate
  enough to ship (docs/benchmarks/refmatch-2026-11-28/). No new evidence changes that.

## Safe handoff design (Option A, documented behavior only)

End-to-end UX, no undocumented hooks anywhere:
1. Photo report screen gets a "Visual search (external)" section with consent text
   naming the destination: "This opens your photo in another app you choose, or in
   Google Lens in the browser. The photo leaves this device only if you continue."
2. Button 1 "Share photo..." - documented Android ACTION_SEND (share_plus, image/*).
   The SYSTEM chooser shows whatever the phone offers (Google app, Chrome, gallery,
   etc.). We do not name or target Lens; we do not promise which targets appear.
3. Button 2 "Open Lens upload page" - launches https://lens.google.com in the browser
   (documented official upload flow per the support page above). The app first exports
   a copy of the photo to a known folder (e.g. Downloads/workbench/) so the user can
   pick it in Lens' own upload control. Manual two-step, always works.
4. Result import is MANUAL: the user can type or paste what they found (a product
   name, a link) into a "candidate" field, or attach a screenshot; the app stores it
   labeled as user-entered evidence, never as verified output.
5. No photo transfer happens without the user's explicit tap; no background upload;
   barcode payloads still never auto-open.

Option B (Cloud Vision Web Detection) stays available if the user later enrolls:
HTTPS REST with his own key in flutter_secure_storage, JSON parsed into the existing
research report UI, per-tap consent naming Google Cloud Vision as the destination.
No accuracy guarantee; quality is not claimed identical to Lens.

Testing when unblocked: unit tests for intent construction + export path; chooser
targets and the Lens upload flow need on-device verification. No build is being made
now; this rides the next approved build.
