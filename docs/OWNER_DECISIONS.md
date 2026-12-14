# Owner decisions: open, and what they block

Recorded in M6.0 (2026-12-14) from audit finding BR-02 and the audit's list of
owner decisions ([audit, §6 "Remaining owner decisions"](audits/2026-12-14/INDEPENDENT_AUDIT.md#classification-index)).
**None of these has been decided.** Engineering work does not decide them:
M6.0 selected no licence, assigned no copyright, renamed nothing, made no
legal assurance and published nothing. This is an engineering record, not
legal advice.

## What each one blocks

| Use | Blocked by |
|---|---|
| Internal alpha (builds handed to named testers) | Nothing below, strictly; a written note to testers that the build is unlicensed and not for redistribution is prudent (1, 2) |
| Public demo or alpha (anyone may download) | 1 licence or "all rights reserved" statement and terms for the build, 2 rights holder in the executable metadata, 3 asset provenance gaps closed, 7 code signing strongly advised (SmartScreen), and the GPU validation of the release candidate |
| Accepting outside contributions | 1, 2 and 8 (no inbound licence today) |
| Commercial release or storefront | All of the above, plus 4 AI-use disclosure, 5 name and trademark clearance, 7 code signing |

## Licensing, ownership and naming

1. **Software and content licence.** The repository is public and has no
   `LICENSE` file. By default no licence is granted: others may view and fork
   on GitHub under GitHub's terms, but may not copy, modify or redistribute
   the code, the project-made art and audio, or the builds. That may be what
   is wanted; "all rights reserved" is a valid choice if it is said
   explicitly. The options (all rights reserved; a permissive or copyleft
   code licence; a separate licence for art and audio; a separate EULA for
   the builds) are the owner's to weigh. `docs/LICENSING.md` holds the
   obligations already met for third-party material.
2. **Rights holder.** The export presets name the company "Relay Nine
   Project" and the copyright "(c) 2026 Relay Nine: BREACH contributors";
   neither is a legal person. The history has three author identities:
   the owner's account and two placeholder identities used by earlier
   automated sessions ("BREACH Dev", "ARM64 PoC"). Once the rights holder is
   decided, set `application/company_name` and `application/copyright` in all
   four presets (the release-metadata check refuses presets that differ).
3. **Third-party assets.** Every third-party asset in the build is CC0 (Poly
   Haven, OpenGameArt); the Godot engine notices are generated and shipped by
   the build (`docs/LICENSING.md`). Open provenance gaps, all owner tasks:
   the OpenGameArt CC0 evidence is not in the repository; the licence of the
   Blender font used for stencils and signs is not recorded; the icon and
   `branding/` have no recorded source.
4. **AI-assisted development.** Most commits carry an AI co-author trailer
   (106 before M6.0; M6.0's commits carry one too). Storefronts and
   publishers may require a disclosure of AI-generated content, and how
   copyright applies to AI-assisted work differs between jurisdictions.
   Decide what to state, where (README, store page, credits), and whether any
   content must be reviewed or replaced first.
5. **Names and trademarks.** "Teslabot" is shown to players (briefing, end
   screen, settings, credits) and resembles a well-known commercial product
   name. "Relay Nine" and "BREACH" have not been searched. Decide whether to
   rename the player-facing enemy name (internal identifiers can stay) and
   commission a trademark search before any commercial use.
6. **History.** Commit `d5593c0` and earlier versions of five capture logs
   contain a local user-profile path. M6.0 removed it from the current files
   (audit BR-15); removing it from history needs a rewrite of published
   history, which M6.0 did not do. Decide whether that is wanted.
7. **Code signing.** The executables are not signed (`codesign/enable=false`;
   `BUILD_INFO.json` says `"code_signed": false`). Windows SmartScreen warns on
   first start. Signing needs a certificate and a key-handling decision; the
   build does not pretend to sign.
8. **Contribution policy.** No CONTRIBUTING file, no inbound licence (a
   contributor licence agreement or a sign-off rule). Needed before outside
   pull requests can be merged.

## Product and process decisions (from the audit)

| Decision | Finding | Needed before |
|---|---|---|
| Acceptance gate before a tag: the full set on a GPU machine against the exported build of that commit | BR-01 | Tagging 0.5.5 or any later version |
| Version bump: the version stays 0.5.5 (no policy says M6.0 bumps it; a new number is chosen when a build is tagged) | BR-12 | The next tag |
| Difficulty and completion targets to tune against telemetry | BR-07 | M6.1 balancing |
| GI strategy for the default preset | BR-05 | M6.2 |
| Renderer fallback policy; whether ARM64 is labelled experimental | BR-14 | A public demo |
| Relocating `captures/`; renaming the default branch `m43-quality-pass` | BR-26 | Any time; affects CI triggers |
| Branch protection with the CI checks required | BR-01 | Any time (a repository setting; M6.0 did not change it) |
| Save and campaign scope | BR-08 | A second mission |
| Controller scope | BR-16 | A public demo, if Steam Deck matters |
