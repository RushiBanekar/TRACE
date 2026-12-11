# Forensics acceptance checklist (user-supplied, 2026-11-28)

User's own words: camera and upload working; metadata (if available) for both; "every
possible data about the image"; for a product: country of origin, type, manufacturer,
ingredients (food), news; for medicine: name, what it treats, how it is taken; for a
place photo: where exactly, via landmarks/buildings/GPS - "basically everything related
to the photo."

Status legend: DONE (implemented + tested), PARTIAL, BLOCKED (with the concrete
blocker), PLANNED (concrete path, awaiting build/authority).

| Item | Status | Evidence / blocker |
| --- | --- | --- |
| Camera capture works | DONE | permission-denied state explicit; device check pending on next install |
| File upload works | DONE | file_picker 13.x bytes path, tested |
| Metadata for both camera + upload | PARTIAL | parser fixed (big-endian OPPO proven on user's real file); image_picker may strip EXIF on camera capture - device verification pending |
| Metadata from every supported location | DONE (scoped) | JPEG EXIF/XMP/COM, PNG tEXt/zTXt/iTXt/eXIf, WebP EXIF/XMP, MP4 ftyp/mvhd; per-field location shown; unsupported vs absent explicit; NOT every format that exists |
| Product name/type | DONE | keyless OFF barcode + OCR-text search, per-field sources |
| Country of origin (distinguishing brand/manufacturing/sold-in) | DONE | split fields; notFound states honest |
| Manufacturing company + background | DONE | Wikipedia with disambiguation rejection + "check it is the right company" label |
| Ingredients (food) | PARTIAL | OFF ingredients when present; Chocobi ingredients not in any primary source - shows notFound, never fabricated |
| Current price | BLOCKED | no keyless trustworthy price API. Search-provider landscape verified 2026-11-28 against official pages: Google Custom Search JSON API CLOSED to new customers, service ends 2027-01-01; Bing Search APIs retired Aug 2025; Brave Search API now prepaid credits (card required, no free tier per current reporting). Any search-key path = user-owned key + his explicit enrollment/billing consent. Key collection for OUR setup goes through the approved secure vault flow (never chat); in-app, the key stays user-entered on his own device (flutter_secure_storage / Android Keystore, never bundled) - accepting direct-device key risk is HIS choice, not ours. Cost control: the app's local monthly query counter limits ONLY this app's calls; it is NOT an account-level spending guard and cannot hard-stop dollars - Google Cloud budget alerts notify but do not cap. No hard-dollar limit is promised. Field stays open until then |
| Accuracy rule (user, 2026-11-28): evidence-backed identification and abstention beat field completion and high confidence numbers, especially for medicines and locations. |
| --- | --- |
| Product news | DONE | Google News RSS matched to identified product; skipped when no product identified |
| Medicine: name/uses/how taken | DONE (scoped, strict gate; host-test only - unit tests + goldens, not yet device-verified) | openFDA keyless lookup on research tap (only when no food product matches). Brand whole-word match ONLY (generic/substance tokens never select a branded product). Uses+directions shown ONLY when strength, formulation AND route are all confirmed in the actual photo text; conflicting form words block; same-brand-different-strength and multi-medicine ambiguity reject; all tested. Label text shown verbatim with openFDA source links: brand, generic, maker, active ingredient+strength, uses (labeled 'not a guaranteed cure'), directions (labeled as the label's own words, no generated dosing), warnings. US-market only: Indian brands show as not identified, never substituted |
| Place: GPS | DONE (scoped; host-test only - unit tests + goldens, not yet device-verified) | GPS EXIF labeled a file fact, not scene proof. On research tap: Nominatim reverse geocode (one request/tap, OSM attribution shown, endpoint constant swappable per OSMF policy) + Wikipedia GeoSearch landmark candidates with distances, labeled candidates-not-verified. Failure degrades to coordinates-only |
| Place: landmarks/buildings without GPS | PLANNED | candidates only from user-tapped research; shown as candidates with basis, never "verified location"; no covert inference |
| Face identification | OUT OF SCOPE | hard boundary, user accepted |
| Interaction requirement for visual matching (user, 2026-11-28) | OPEN | one upload inside the app -> matching runs automatically -> results return inside the app's report. Leaving the app for Lens or a manual upload is NOT fulfillment. No documented Google Lens results API found as of 2026-11-28; among the Google interfaces checked (Lens support pages, Cloud Vision docs), the only official results-in-app route found is Cloud Vision Web Detection (requires his billing-enabled Google Cloud project; not Lens-identical results); other providers were not exhaustively checked. Local DINOv2 matcher route open (smoke-tested, see docs/benchmarks/dinov2-smoke-2026-11-28/). External Lens button, if ever added, is an optional shortcut only |
| Non-food brand recognition | PARTIAL | no small on-device general logo model integrated; keyless path = Open Products Facts (sparse) + Wikipedia + user-tapped search; CSE key path covers this too |

## Current staged artifacts (personal Drive, rushi.banekar@gmail.com)
- v0.3.0 arm64 7z: file id 1j6A9OFLl0KZobO66HKCuBgtqz4BKvERJ (22,066,297 bytes, under the 26,214,400 cap). Contains app-arm64-v8a-release.apk (70,153,886 bytes), package dev.workbench.workbench, versionCode 6005 (split-per-abi offset over pubspec 0.3.0+4005), versionName 0.3.0, signed with the same debug key as every prior delivery (cert SHA-256 23c52c291ca87bcc0eb32bacd1862727958993eef39faf6d9f4cc6a477b7e640), install-over update. Built 2026-11-28 from HEAD 0feca01 (forensics + medicine/place + translation); 117/117 tests, 0 analyzer errors. Native code: 9 lib/arm64-v8a entries; origin established as the new ML Kit translation deps (com.google.mlkit:translate:17.0.3 and language-id:17.0.6 AARs, verified in the gradle cache) - expected Google code, no other unexpected native module.
- v0.3.0 source snapshot 7z: file id 1vl5cEFpGnlCw_utm4A734Q1oTIcPMab0 (4,623,580 bytes), git archive of HEAD 0feca01.

## Superseded artifacts (kept, not delivered)
- v0.2.0 7z 15NKJ-a7XqrSWUasqkBrQralM9KVaRZNA + source 1u4TAepArJ88Fu16XXbLyK0PpAe6_hgPH: pre-QA, superseded by v0.2.1. Do not deliver; trash decision held by parent.
- v0.2.1 7z 1ARgCgzJUo_J16SnxodHjXZ4ClF4Is_ZL + source 1gRaEOzQWNtqibceRGfOYXntA99ezV8QY: staged 2026-11-28; lacks medicine/place/translation code - superseded by v0.3.0. Do not deliver.
