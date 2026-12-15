# Upstream Catch-Up Tracker

TransPeek is a fork of [cosZone/MoePeek](https://github.com/cosZone/MoePeek)
(AGPL-3.0). The fork link is kept on purpose: it gives the ahead/behind
counts, the compare diff, and the pull-request path back to upstream.
Detaching the fork would remove those tools without changing the licence
or the app name, so it is not planned.

## Rules

- **Never press "Sync fork".** It merges all of upstream `main` into ours;
  the apps have diverged (name, features, architecture), so that merge
  conflicts everywhere. Catch up by cherry-picking selected commits only.
- One long-lived branch: `feature/upstream-catchup`. Each round, merge the
  latest `main` into it, cherry-pick the chosen upstream fixes, let CI go
  green, live-test, then merge back. The branch is kept after merging.
- A large, risky area gets its own branch named
  `feature/upstream-catchup-<area>` (for example
  `feature/upstream-catchup-ocr-vision`) so it cannot break small fixes.
- Small bug fixes are the usual candidates. Upstream features are taken
  only when they fit TransPeek's direction; otherwise they are recorded
  below as skipped, with the reason, so they are not re-reviewed.
- Every round updates this file in the same batch: check date, ahead/behind
  counts, and the status of each reviewed commit.

## How to check

On the repository page, the "diverged" line shows ahead/behind counts.
Opening the behind count lists the upstream commits not yet in TransPeek,
each with its diff. Review that list against the table below; anything
newer than the last check date is unreviewed.

## Status

- Last checked: 2026-12-16
- Ahead: 708 commits · Behind: 26 commits
- Merge base with upstream: `15ec28e` (fork point, 2026-11-07)

## Reviewed upstream commits (behind list at last check)

| Date | Commit | Change | Status |
|---|---|---|---|
| 2026-11-01 | `b48cd15` | Show silent OCR failures as a toast | Deferred — review with the OCR Vision area |
| 2026-11-09 | `c23f714` | Merge silent OCR toast fix | Deferred — merge commit, follows `b48cd15` |
| 2026-11-09 | `773c028` | Adopt Easydict OCR recognition architecture | Deferred — large area, own branch if taken |
| 2026-11-09 | `8647ae3` | Merge fork main before Easydict OCR architecture | Skipped — merge commit |
| 2026-11-09 | `0f4590a` | Align modern Vision fallback with Easydict | Deferred — OCR Vision area |
| 2026-11-09 | `92ac4be` | Isolate Vision in a one-shot helper process | Deferred — OCR Vision area |
| 2026-11-09 | `82fea87` | Allow cold Vision warmup to outlive interactive timeout | Deferred — OCR Vision area |
| 2026-11-09 | `79c171c` | Harden one-shot worker lifecycle | Deferred — OCR Vision area |
| 2026-11-10 | `3d1b0a5` | Keep Vision out of main executable, resolve helper | Deferred — OCR Vision area |
| 2026-11-10 | `07aa794` | Restore silent recognition, bound worker lifecycle | Deferred — OCR Vision area |
| 2026-11-25 | `19a2b7c` | Bound cold Vision model compilation wait | Deferred — OCR Vision area |
| 2026-11-26 | `398393b` | Use CPU for compatibility recovery | Deferred — OCR Vision area |
| 2026-11-26 | `9ee79ad` | Pin all recovery stages to CPU | Deferred — OCR Vision area |
| 2026-11-26 | `8fa3ef8` | Reuse in-process Vision engine without recovery | Deferred — OCR Vision area |
| 2026-11-26 | `fb975cf` | Propagate cancellation through Vision and capture | Deferred — OCR Vision area |
| 2026-11-26 | `741ea0d` | Reuse Vision session, avoid E5 cache failures | Deferred — OCR Vision area |
| 2026-11-27 | `b9b9018` | Fall back to CPU after accelerated failures | Deferred — OCR Vision area |
| 2026-12-11 | `761e82d` | Fix Bing provider error handling for HTTP-200 failures (#124) | Taken 2026-12-16 on `feature/upstream-catchup` |
| 2026-12-11 | `6459977` | Strip leading `<thought>`/`<think>` blocks from LLM streams (#126) | Taken 2026-12-16 on `feature/upstream-catchup` |
| 2026-12-11 | `5ab63ff` | Add Hebrew as a translation language (#122) | Skipped for now — language list grows with UI localisation round |
| 2026-12-11 | `ca0b5e4` | Display right-to-left languages right-to-left in the popup (#129) | Deferred — revisit with Hebrew/RTL support |
| 2026-12-11 | `b5c4598` | Merge PR #134 into dev/ocr-vision-reuse | Skipped — merge commit |
| 2026-12-11 | `d4b1d32` | Initialise Vision lazily on first OCR | Deferred — OCR Vision area |
| 2026-12-11 | `7992da6` | Add Hebrew UI localisation (#125) | Skipped for now — UI languages are English, then Vietnamese |
| 2026-12-11 | `7376e94` | Merge PR #139 dev/ocr-vision-reuse | Skipped — merge commit |
| 2026-12-11 | `623727c` | Resizable Settings window; `max_completion_tokens` in OpenAI test (#141) | Skipped — TransPeek Settings is already resizable; check the OpenAI test part if that provider misbehaves |

## Notes

- The OCR Vision series is a real upstream architecture change (helper
  process, E5 cache failures, CPU fallback). TransPeek OCR has its own
  Tesseract fallback, so this area is ported selectively on
  `feature/upstream-catchup-ocr-vision` only if live OCR failures show the
  need — not copied wholesale.
- Upstream issue #131 (2026-11-08, TransPeek UI ideas: Settings top bar,
  dictionary bar, selectable results) was closed by upstream on 2026-12-11
  with thanks; they implemented resizable Settings and noted the rest.
  Checked 2026-12-16: upstream has not adopted the dictionary bar.
- Anything sent to upstream (issue, pull request, comment) is drafted and
  approved by Manh first, with the exact scope he named.

## Links

- [Structure map](STRUCTURE_MAP.md)
- [Decisions](DECISIONS.md)
- [Task queue](TASK_QUEUE.md)
- [OCR text capture](FEATURES/OCR_TEXT_CAPTURE.md)
