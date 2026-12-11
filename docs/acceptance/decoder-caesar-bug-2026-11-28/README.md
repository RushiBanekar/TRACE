# Decoder bug: Caesar shift-3 input produces garbage best-result (2026-11-28)

Source: user report via WhatsApp 12:43 IST + screenshot (user-screenshot.jpg,
preserved). User's explicit ordering: fix AFTER current Forensics work.

## Verified transcription (read directly from user-screenshot.jpg)

Input as typed by the user:
    KHOOR ZRUOG! WKH WUHDVXUH LV KLGGHQ XQGHU WKH ROG RDN WUHH.

Expected decode (Caesar shift -3):
    HELLO WORLD! THE TREASURE IS HIDDEN UNDER THE OLD OAK TREE.

App's actual best result: a "ROT47 -> Atbash" chain of punctuation garbage;
only 4 other candidates shown, all Atbash/ROT47 chains. The correct Caesar
decode appears NOWHERE.

## Root cause (code inspection, lib/core/decoder.dart)

- caesarBrute() (all 25 shifts, scored, topN) EXISTS (line 256) and is
  unit-tested in isolation (test/decoder_test.dart:52).
- autoDecode() (line 393) - the only path the UI calls
  (lib/ui/decoder_screen.dart:28) - NEVER calls caesarBrute. Its
  substitution transforms are only ROT13, Atbash, Reversed (line ~385).
- With no correct candidate in the search space, scored garbage chains
  (ROT47 -> Atbash etc.) take the top slots. Garbage-in, garbage-ranked.

## Fix direction (implementation in next batch, not this one)

- Add Caesar to autoDecode's search: at each node containing letters, take
  caesarBrute(node.text, 1) and enqueue it under the same +12
  englishScore improvement bar as other scored transforms, path label
  "Caesar -N". Cost bounded: 25 shifts per visited node, existing
  400-node/depth-5 guards unchanged.
- Regression tests (from this exact report): the screenshot input above
  must rank "HELLO WORLD! ..." first, path ["Caesar -3"]; 'khoor zruog'
  sanity; existing 28-test decoder suite must stay green.

## Supported algorithms (auto mode, current) and honest limits

Tried automatically: Base64, Base32, Hex, 8-bit binary, decimal byte
codes, URL encoding, HTML entities, Unicode escapes, Morse, ROT47, ROT13,
Atbash, reversal - chained up to depth 5 with score-guided pruning.
After the fix: all 25 Caesar shifts ranked by English-likeness.
Cannot honestly promise: keyed ciphers (Vigenere, AES, any
password/key-based scheme), arbitrary historical ciphers, or "every known
algorithm instantly" - keys and combinatorial search are real limits.
