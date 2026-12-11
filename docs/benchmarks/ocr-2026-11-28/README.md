# OCR benchmark record - PaddleOCR local run, 2026-11-28

Purpose: measure what PaddleOCR actually does on the user's two real photos
(snack box, worn Milton bottle), after the user asked whether PaddleOCR is
effective for worn/curved packaging text. Everything here is a measured run;
interpretations are separated from measurements at the bottom.

## Environment

- PaddleOCR Python package 3.7.0, PaddlePaddle 3.3.1, CPU only, Linux x86_64 sandbox.
- Official models auto-downloaded from Paddle's model host into
  ~/.paddlex/official_models; manifests preserved under models/<name>/
  (config.json + inference.yml per model). Sizes on disk:
  - PP-OCRv5_mobile_det 4.8MB, PP-OCRv5_mobile_rec 17MB
  - japan_PP-OCRv3_mobile_rec 10MB, PP-LCNet_x1_0_textline_ori 6.7MB
  - PP-OCRv5_server_det 85MB, PP-OCRv5_server_rec 82MB, UVDoc 31MB
- Runtime quirk (measured, not opinion): PaddlePaddle 3.3.1's oneDNN static
  executor raised
  `NotImplementedError: ConvertPirAttribute2RuntimeAttribute not support
  [pir::ArrayAttribute<pir::DoubleAttribute>]` on first inference. All
  successful runs below therefore used `enable_mkldnn=False`, which is slower
  than a tuned build and should not be read as peak PaddleOCR performance.
- Version distinction: PaddleOCR's current docs advertise PP-OCRv6
  (50-language unified model). The models benchmarked here are PP-OCRv5
  (plus the older japan_PP-OCRv3 recognition model), because those are what
  PaddleOCR 3.7.0 fetched for the mobile/server OCR pipeline used. The v6
  doc claims were NOT benchmarked.

## Inputs (exact bytes)

Originals (user's own photos, in /downloads):
- snack:  image-e5685226.jpg, 3000x4000, sha256 0f1c176aba1a2dfade44bdc1110b5420a1227057838305b5cd4f0dcbe380fe26
- bottle: image-a5a0633c.jpg, 3072x4096, sha256 c0590fbd227cc37bdcacafb1207722ce50834b290ed0ad74f19d2ad56e89a318

Derived inputs (preserved in inputs/):
- snack_1280.jpg        960x1280,  sha256 3bc9bbc653f0df479b142964c50f3cfd7db71646f5f3ca9517baf20c5b659fea
                        PIL Image.thumbnail((1280,1280)), saved quality=92
- bottle_1280.jpg       960x1280,  sha256 a61cc1f2f0f444bcfb025bad5533e93e31a7e20623501a97f13802ce6f62d484
                        same resize options
- bottle_label_crop.jpg 1600x1067, sha256 e5172e5c0b8ecff83308831f9c13f03551f1f9ce079c6cf46464acd87a274795
                        crop (0, 0.25h)-(w, 0.75h) of the original at full
                        width, then thumbnail((1600,1600)), quality=92

Downscaling was necessary: detection on the full 4000px image was OOM-killed
in this sandbox (exit 137) before any result. This is a sandbox memory
limit, not a PaddleOCR accuracy result.

## Runs (scripts preserved: run.py, run2.py, run3.py, run4.py; logs in logs/)

1. snack_1280, PP-OCRv5_mobile_det + PP-OCRv5_mobile_rec (lang=en),
   orientation/unwarping off, mkldnn off, cpu_threads=2 - 2.4s, 9 lines:
   0.507 天SF | 0.950 Tohato | 0.945 BANDAI NAMCO | 0.305 爱 |
   0.866 チョコレート味 | 0.765 加 | 0.887 おやつはチョコビ | 0.000 (empty) | 0.984 BAN
   (logs/full.log)
2. bottle_1280, same mobile config - 1.3s, 1 line: 0.133 博 (logs/full.log)
3. snack_1280, PP-OCRv5_mobile_det + japan_PP-OCRv3_mobile_rec - 1.8s,
   9 lines, misreads the same visible text (e.g. チョコレート株 for 味,
   "Yahato" for Tohato) (logs/full2.log)
4. bottle_1280, PP-OCRv5_mobile_det + PP-OCRv5_server_rec (82MB, not
   mobile-realistic) + textline orientation - 1.7s, 1 line: 0.115 好
   (logs/full2.log)
5. bottle_1280, PP-OCRv5_server_det + server_rec + UVDoc unwarping:
   process OOM-killed (exit 137), no result (logs/full3.log)
6. bottle_label_crop, mobile det+rec + textline orientation - 2.7s,
   junk only: 0.000/0.000/0.362 "21"/0.158 "/" (logs/full4.log)

Annotated detection renders (mobile det+rec, run with render.py) in renders/.

## Measured facts only

- On the snack photo, PP-OCRv5 mobile recovered the visible box text,
  including one true line (おやつはチョコビ) beyond the four lines recorded
  in test/live_capture_fixture.dart, plus several low-confidence noise lines.
- On the bottle photo, none of the five configurations that completed
  produced a usable line; every output was a low-confidence junk glyph.
- The dedicated Japanese recognition model performed worse than the
  multilingual mobile model on the snack photo.
- The heaviest pipeline (server det+rec + UVDoc unwarping) could not run in
  this sandbox at all (OOM).

## Interpretations (corrected after review; earlier stronger claims withdrawn)

- test/live_capture_fixture.dart's chocobiOcrLines are fixture-derived
  transcription of the visible box text (the fixture header says so). ML Kit
  has never executed in any environment we control; no device OCR capture
  from the user's phone exists. There is therefore NO measured ML Kit
  baseline, and no measured engine-vs-engine comparison is possible. The
  earlier statement "PaddleOCR mobile ≈ ML Kit" is withdrawn.
- ML Kit is NOT zero APK weight. The shipped APK bundles
  com.google.mlkit:text-recognition-japanese:16.0.1: libmlkit .so files
  ~22MB plus ~5.4MB of OCR/label/barcode model assets (measured from
  app-arm64-v8a-release.apk). The earlier "zero APK size" claim was wrong.
- The bottle runs show only that these five PaddleOCR configurations, at
  these resolutions, in this CPU sandbox, did not recover the worn
  lettering. They do not prove that no local/free engine could ever help on
  this or other photos, and UVDoc's OOM says nothing about its curved-text
  capability.
- What can honestly be said to the user: PaddleOCR worked well on the
  legible snack text (with some noise), and failed on the worn bottle text
  in every configuration we could run. No universal accuracy claims.
