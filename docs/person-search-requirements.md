# Person search (OSINT module) - scoped requirements

From Rushi, 28 Nov 2026 (WhatsApp): "the OSINT part of the application where I can
get info about anyone when I enter their name, email, etc, I want the ai, or the
application itself to first see if the person is related to me, whether through
friends, or mutuals so that duplicates can be avoided, and I want the real data
just by the name of the person, I am serious about this."

## What this means for the design

1. **Real, sourced data only.** Every finding names its source. No profile is ever
   synthesized or filled in to satisfy a query. "Not found" is a valid result.
2. **A name alone does not identify a person.** One query can produce MULTIPLE
   candidate matches. Candidates stay separate - never auto-merged. The UI shows
   them side by side and asks for another detail (city, handle, photo) to narrow.
3. **Relationship clues are hints, not proof.** Known relations (friends, mutuals)
   RANK and LABEL candidates ("possibly known to you via X"); they never confirm
   identity and never merge two people. This is the deduplication aid he asked for:
   it avoids showing the same already-known person as a new find.
4. **Relationship input starts user-supplied.** Phase 1 uses relationships he enters
   himself or contacts he explicitly imports. No social/contact account access is
   authorized by his request; any such connection is a separate ask.
5. **Guardrails apply (see architecture File):** consenting people and authorized
   investigations only; public visibility is not blanket permission to collect and
   republish; a name attached to a detail is a lead, never proof.

## Phasing

- V3 (with the FastAPI backend + OSINT connectors): username/search connectors with
  source logging and rate limits; candidate list UI; relationship ledger
  (manually entered + explicit import).
- The relationship ledger reuses the evidence log's append-only model: every
  relationship entry records who added it and when.

## Cross-platform clarification (Rushi, 28 Nov 2026)

"the app should find the data of a person through every site, instagram, facebook,
linkedin, X, etc" - target connectors named by him: Instagram, Facebook, LinkedIn,
X, others over time.

Design consequences:
- Each platform is a separate connector with its own PERMITTED access method.
  No connector is promised before its access path exists; "every site" is the
  aspiration, not a guarantee.
- Every source reports one of three states per lookup: checked / not accessible /
  not found - never silently skipped, never implied coverage.
- An account on a platform is attached to a candidate only with evidence it is the
  same person; platform matches are leads, not proof.
- His reference design (CYBER_CORE dashboard HTML) supplies visuals only; its
  contents (pentest tooling, fake stats) are imaginary and out of scope.

## Verifiable findings (Rushi, 28 Nov 2026)

"I want the app to display the photos or links related to that data too, so I can
verify by myself."

- Every finding carries its source link, tap to open.
- Where the source has a related photo/preview AND fetching/showing it is
  permitted, the finding shows it; otherwise the link alone.
- No fabricated or stock imagery, ever. No photo implies face identification:
  a matching photo is a clue for HIM to judge, never proof of identity.
- Candidate profiles stay separate; photos/previews belong to their candidate.
