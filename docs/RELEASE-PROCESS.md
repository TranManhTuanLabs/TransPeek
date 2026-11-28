# How to publish a TransPeek release (manual steps)

A Release is a tag (e.g. `v0.1.0`) + a GitHub Release with the app ZIP +
`appcast.xml`. Only a real Release makes Sparkle ("Check for Updates")
notify users — the CI artifact alone never does (see
`TEST-BUILD-WORKFLOW-GITHUB/GIT-CI-BUILD-SETUP.md` §3, "Artifact ≠ Release").

**Who does what:** Muse does every step below, on the VM and in the
browser. Manh does nothing — no Terminal, no signing on his Mac. He only
downloads the app from the Releases page afterwards (see §5).

## 0. Before you start

- **Version:** `MARKETING_VERSION` in `Project.swift` is the single
  source of truth (SemVer, since 2026-11-28) — it follows TransPeek's
  own SemVer line starting at 0.1.0 (patch for bug fixes, minor for new
  features, major 1.0.0 when the app is stable and feature-complete).
  `test.yml` and `release.yml` both read it; no version is typed in
  anywhere. Bump rule: since 2026-11-29 the bump is AUTOMATIC —
  `release.yml` bumps `MARKETING_VERSION` to the next patch version
  right after creating the release (a bot commit, e.g. 0.1.14 →
  0.1.15), so the version can never be left stale. A version-only
  change to `Project.swift` starts no Tests run (it is in `test.yml`'s
  `paths-ignore`); the new version takes effect on the next code push.
  If a minor/major bump is wanted instead, edit `Project.swift` by
  hand afterwards. Safety net: a guard step in `release.yml` fails the
  run before any test or release step if the version was already
  published (a stale version would make the release step UPDATE the
  published release and unpublish it).
- **Green build:** a Tests run on main must be SUCCESS, carrying
  that version and the current Sparkle EdDSA public key. (Every code push
  builds the app; the `[build-app]` gate was removed.) The app's build
  number (`CFBundleVersion`) is the CI run number (v0.1.0: run #126, app
  0.1.0 build 126).
- **EdDSA private key:** on the VM at
  `signing/transpeek-sparkle-eddsa.key` (mode 600). Never commit it, never
  paste it into chat or docs — back it up like the code-signing key. The
  matching public key is in `test.yml` (both build steps) and is public,
  safe to quote: `+aGGc4fF2j3XJ3maoDbbwh/MmxP7BqDBdRs4A/r8f2M=`.
- **If the private key is ever lost:** generate a new keypair and rotate
  the public key in `test.yml` *before* the release build (see
  `TEST-BUILD-WORKFLOW-GITHUB/GIT-CI-BUILD-SETUP.md` §4, 2026-11-11 entry). A release shipped with
  the old key cannot be verified with a new one.

## 1. Download the CI artifact and check the app

1. GitHub → Actions → the green run → download the `TransPeek-macOS`
   artifact.
2. Verify size + SHA-256 against what GitHub reports for the artifact
   (v0.1.0: 14,279,201 bytes,
   SHA-256 `6f99850f4168f820cc2525774cacbb972a2d45018fe973aa243c8cd7c8e96548`).
3. Unzip and check the app inside (the VM has no macOS `defaults`, so
   read the plist with Python):
   ```bash
   python3 -c "import plistlib; d=plistlib.load(open('TransPeek.app/Contents/Info.plist','rb')); print(d.get('CFBundleShortVersionString'), d.get('CFBundleVersion'), d.get('SUPublicEDKey'), d.get('SUFeedURL'))"
   # must print: <version> <run number> <current EdDSA public key> https://github.com/TranManhTuanLabs/TransPeek/releases/latest/download/appcast.xml
   ```
   Also confirm `_CodeSignature/CodeResources` exists inside the app.
4. Re-zip the app as the release file users download:
   ```bash
   ditto -c -k --keepParent TransPeek.app TransPeek-<version>.zip
   ```
   (v0.1.0: `TransPeek-0.1.0.zip`, 14,408,228 bytes,
   SHA-256 `c5c2664a4c11a629721567c277b7cf65fa4b0635c28d6b6b3e30e4e5934da848`.)

## 2. Write `appcast.xml`

One `<item>` per release (keep older items in the file, newest first, so
users on older versions still see their update path). Fields that change
every release:

- `<title>TransPeek <version></title>`, link to the release tag page.
- `<sparkle:version>` = the build number (CI run number).
- `<sparkle:shortVersionString>` = the version.
- `<enclosure url="https://github.com/TranManhTuanLabs/TransPeek/releases/download/v<version>/TransPeek-<version>.zip" ... length="<zip byte size>" sparkle:edSignature="<base64 signature from §3>" />`
- `<pubDate>` in RFC 2822 UTC, e.g. `Tue, 11 Nov 2026 12:33:00 +0000`.

The v0.1.0 file (1,840 bytes) is the worked example: title, description
with the feature list, `sparkle:os="macos"`,
`type="application/octet-stream"`.

## 3. Sign the appcast (EdDSA) — this is NOT code signing

"Signing" here means two completely different things — this is the part
that causes confusion:

- **Code signing (ký app): already done.** CI signed the app at build
  time with the self-signed certificate "TransPeek Self-Signed
  100Years". Nobody re-signs the app. No Mac, no Terminal on Manh's
  side, no key or keychain needed.
- **Appcast signing: the only signing in this step.** It stamps the
  *appcast file* (via a signature of the ZIP) with the EdDSA private
  key, so the app trusts that the update is genuine and not a forged
  file. One command, on the VM:

```bash
openssl pkeyutl -sign -rawin \
  -inkey signing/transpeek-sparkle-eddsa.key \
  -in TransPeek-<version>.zip \
  -out TransPeek-<version>.zip.sig
base64 -w0 TransPeek-<version>.zip.sig   # paste this value into sparkle:edSignature
```

Verify before publishing (the signature is 64 raw bytes; the base64 in
`appcast.xml` must match `base64 -w0` output exactly, and the XML must
parse):

```bash
openssl pkey -in signing/transpeek-sparkle-eddsa.key -pubout -out /tmp/sparkle-eddsa.pub
openssl pkeyutl -verify -rawin -pubin -inkey /tmp/sparkle-eddsa.pub \
  -sigfile TransPeek-<version>.zip.sig -in TransPeek-<version>.zip
# must print: Signature Verified Successfully
python3 -c "import xml.etree.ElementTree as ET; ET.parse('appcast.xml'); print('XML OK')"
```

(v0.1.0: signature
`+cIy8hyxa8X69Tc5ZiTgq6OVhKSXWh4DPc9R2M3FgGqlP0OLrvB1cAdDy6o3KU6xhXu/IwahUSt99O6glUkyDw==`,
verified against the new public key.)

## 4. Publish the GitHub Release (browser)

1. Releases → "Draft a new release" → "Choose a tag": create
   `v<version>` from the release commit (v0.1.0: from `3a5acf1`).
2. Title `TransPeek <version>`, release notes describing the version.
3. Attach `TransPeek-<version>.zip` + `appcast.xml`.
4. **NOT draft, NOT prerelease** — so it becomes the Latest release
   and the `releases/latest/download/appcast.xml` feed URL works.
5. Publish.

Note: pushing a tag also triggers the `Release` workflow
(`.github/workflows/release.yml`). **That workflow is GREEN since
2026-11-12 (Release run #7 attempt 4) and runs direction B since
2026-11-13 (proven by Release #17, all 22 steps green)** — it runs the
tests, downloads the exact app artifact `test.yml` already built and
signed for this commit, verifies it, builds the DMG, generates the
appcast with the Sparkle EdDSA key, and creates a draft GitHub Release
with all 5 files (ZIP + DMG + appcast + PopClip/OpenClip). It does NOT
archive or sign the app again. The manual steps in §1–§3 below are now
the **fallback** (and how v0.1.0 was published); the current manual
method is `docs/MANUAL-RELEASE.md` (Sparkle `generate_appcast`, the
same tool the workflow uses) — §3's openssl hand-signing is the older
method, kept for reference. Full history of what was broken and fixed:
`TEST-BUILD-WORKFLOW-GITHUB/GIT-CI-BUILD-SETUP.md` §4 (direction B, Release #15/#16 fixes,
Release #17 proof, Tests #144).

**Release is dispatch-only.** The Release workflow runs only from a
manual dispatch (Actions → Release → Run workflow); pushing a tag no
longer triggers it (the tag trigger was removed). The workflow reads
the version from `Project.swift` (no version is typed in), finds the
latest green Tests run for the current commit, verifies the downloaded
app's version matches the release version, and creates a draft. After
the stable release is created, the workflow deletes the source
pre-release (`v<version>.<Tests run>`) so the Releases page keeps only
the newest pre-release plus the stable releases.

Verify after publishing, independently of the publish step:

- Feed: `https://github.com/TranManhTuanLabs/TransPeek/releases/latest/download/appcast.xml`
  → HTTP 200, byte-identical to the signed file (`diff`).
- ZIP link: `https://github.com/TranManhTuanLabs/TransPeek/releases/download/v<version>/TransPeek-<version>.zip`
  → HTTP 200, full byte count.
- Release API: tag `v<version>`, `draft=false`, `prerelease=false`.

## 5. What Manh needs to do

Nothing. Download the app from the Releases page and use it like any
previous build. First launch: right-click → Open, grant Accessibility +
Screen Recording once. Quit the old app before opening the new build, so
permissions attach to the newly signed build. From the next version on,
Sparkle "Check for Updates" reports the new version automatically,
because the feed now exists.

## 6. Next release checklist (short)

0. Decide: **automatic** (make sure the latest green Tests run already
   carries the version to release, then dispatch the Release workflow —
   it reads the version from `Project.swift`, no version typed in —
   review the draft, publish it) or **manual**
   (`docs/MANUAL-RELEASE.md`). Automatic is the default now. If a
   workflow is red, read its log first (`TEST-BUILD-WORKFLOW-GITHUB/GIT-CI-BUILD-SETUP.md` §4
   has the history of every failure and fix) — a 0-step run is a
   GitHub capacity problem, not a code problem: re-run and wait, do
   not switch direction. Direction B: the Release workflow ships the
   exact app artifact the green Tests run built — it never rebuilds
   or re-signs the app. After the release it deletes the source
   pre-release, so only the newest pre-release remains, and it
   auto-bumps the version for the next release. A guard step fails the
   run early if the version was already published.
1. Check `MARKETING_VERSION` — since 2026-11-29 the release workflow
   bumps it automatically after each release (next patch), so it should
   already be the upcoming version. Only bump it by hand if a
   minor/major bump is wanted, or if the auto-bump push failed (the run
   would have gone red). A version-only change starts no Tests run; the
   new version takes effect on the next code push.
2. Wait for the run to go green; note the run number (= build number).
   The app in that build must report the version to release.
3. Dispatch the Release workflow (draft → publish), or follow
   `MANUAL-RELEASE.md` with the new version/build numbers.
4. If the EdDSA key or the code-signing certificate ever changes,
   rotate first (see `TEST-BUILD-WORKFLOW-GITHUB/GIT-CI-BUILD-SETUP.md` §4) and rebuild before
   releasing.

## History

- **v0.1.0 — 2026-11-11 19:34, first public release.**
  Run #126 (commit `d84f0ff`) SUCCESS, app 0.1.0 (build 126) + new EdDSA
  key. Release: https://github.com/TranManhTuanLabs/TransPeek/releases/tag/v0.1.0 —
  tag `v0.1.0` from `3a5acf1`, 2 assets (`TransPeek-0.1.0.zip`,
  14,408,228 bytes + `appcast.xml`, 1,840 bytes). Feed URL and ZIP link
  verified 200 with matching bytes.
- **2026-11-12 00:23 — Release workflow goes green (run #7 attempt 4,
  commit `47d86ab`).** First green `release.yml`: all 24 steps pass,
  draft `v0.0.0-dev` created with 5 assets (`TransPeek-v0.0.0-dev-macOS.zip`
  7.85 MB, `.dmg` 7.79 MB, `appcast.xml` 2.5 KB, PopClip 519 B,
  OpenClip 649 B). The draft is filed under auto-generated tag
  `untagged-12395624d4c68df7eac6` (the `v0.0.0-dev` tag never existed as
  a git tag) — push the tag first for real releases. v0.1.0 remains the
  only published/latest release; the draft does not affect the Sparkle
  feed. History of the fixes: `TEST-BUILD-WORKFLOW-GITHUB/GIT-CI-BUILD-SETUP.md` §4.

## Liên kết

- [Phát hành thủ công](MANUAL-RELEASE.md)
- [Lộ trình](MASTER_PLAN.md)
- [Bản đồ docs](STRUCTURE_MAP.md)
