# SwiftRead APK — speed ↔ wpm step table (real data from Manh, 15/12/2026)

- Status: evidence for a pending decision (PLAN chat, repo
  TransPeek-Windows highlight timer): keep TransPeek's own wpm steps
  with speed equivalence, or adopt SwiftRead's milestones. Waiting on
  Windows Build #418 test + log first. Good listening points Manh will
  edit/update later.
- Related: `../autoswitch-language-id/` (voice switching design),
  `../tts-speechify-naturalreader/` (SwiftRead source read 24/11/2026).

Source: Manh read the steps off the SwiftRead APK UI and sent them in the
PLAN chat, 15/12/2026 02:17. Entries he marked "wpm" are the milestones;
good listening points he will edit/update later.

## Pattern

- **1x = 150 wpm.** Speed multiplier = wpm / 150, rounded to 1 decimal
  (0.07x at 10 wpm is 10/150 = 0.067; rounding visible from 40 wpm up).
- **Step: 10 wpm**, from 10 wpm to **700 wpm cap** (~4.67x).
- Milestones: 40 wpm (0.3x), 150 (1x), 180 (1.2x), 210 (1.4x),
  240 (1.6x), 270 (1.8x), 300 (2x), 330 (2.2x), 360 (2.4x), 380 (2.5x),
  390 (2.6x), 450 (3x), 600 (4x), cap 700.
- Manh's note (15/12/2026): **40 wpm / 0.3x is the practical listening
  floor** — below that is not really listenable for normal use. The
  sub-1x range exists to serve listeners who need much slower speech:
  people who are ill, or with congenital brain conditions /
  developmental delay. Keep this in mind for TransPeek's own speed
  range, and for later marketing around supporting these listeners —
  slow speeds are an accessibility feature, not a leftover.
- Note: 620 wpm is missing in the transcription (610 → 630); probably a
  typing skip, to confirm.

## Full table as sent

0.07x-10, 0.1x-20, 0.2x-30, 0.3x-40, 0.3x-50, 0.4x-60, 0.5x-70,
0.5x-80, 0.6x-90, 0.7x-100, 0.7x-110, 0.8x-120, 0.9x-130, 0.9x-140,
1x-150, 1.1x-160, 1.1x-170, 1.2x-180, 1.3x-190, 1.3x-200, 1.4x-210,
1.5x-220, 1.5x-230, 1.6x-240, 1.7x-250, 1.7x-260, 1.8x-270, 1.9x-280,
1.9x-290, 2.0x-300, 2.1x-310, 2.1x-320, 2.2x-330, 2.3x-340, 2.3x-350,
2.4x-360, 2.5x-370, 2.5x-380, 2.6x-390, 2.7x-400, 2.7x-410, 2.8x-420,
2.9x-430, 2.9x-440, 3x-450, 3.1x-460, 3.1x-470, 3.2x-480, 3.3x-490,
3.3x-500, 3.4x-510, 3.5x-520, 3.5x-530, 3.6x-540, 3.7x-550, 3.7x-560,
3.8x-570, 3.9x-580, 3.9x-590, 4x-600, 4.1x-610, 4.2x-630, 4.3x-640,
4.3x-650, 4.4x-660, 4.5x-670, 4.5x-680, 4.6x-690, capped 700 wpm.

## Against TransPeek measurements

- SwiftRead base 1x = 150 wpm. TransPeek-Windows highlight timer base
  was raised 175 → 195 wpm at 1x (Build #418) because Manh's real logs
  (#417) showed the Windows system voice outrunning a 175 wpm timer at
  1x/1.2x/1.5x.
- Copying SwiftRead's table wholesale would put the timer back below
  the measured voice rate on Windows (different voice, possibly
  different word counting). Options when Manh decides: keep TransPeek's
  measured base and borrow only the step shape (10 wpm steps), or adopt
  SwiftRead's milestones with TransPeek's base rescaled.
- Decision pending (PLAN chat): own wpm steps + speed equivalence, or
  SwiftRead milestones. Waiting on Build #418 test + log first.
- **Linking speed ↔ wpm is also undecided** (Manh 15/12/2026):
  SwiftRead links them into one control (speed = wpm/150); TransPeek
  currently keeps voice speed and wpm separate. Whether to link them
  into one control or keep two is decided later, during
  implementation, together with the wpm steps.
