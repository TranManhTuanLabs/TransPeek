# Bugs / limitations found
Read 2026-12-01 via search / browser_open.

- speechsynthesisd stuck (old, undated Stack Overflow mirror): https://www.exchangetuts.com/nsspeechsynthesizer-get-siri-voices-on-macos-1640327106200125
  - "AVSpeechSynthesizer on macOS: It works, but it's buggy and you have to kill the service from time to time." If only didCancel fires, kill `pgrep speechsynthesisd` then retry. Old report, not tied to Sonoma/Sequoia/Tahoe.
- Apple Developer Forums, macOS 26.6.2 (25G83), Mac Catalyst, Enhanced voice com.apple.voice.enhanced.en-GB.Daniel: with App Sandbox enabled (no other capabilities) the same code "no longer produces audible speech"; with sandbox disabled it works. Filed FB24170972, 2026-08-08. Search result only gave the generic forums topic URL https://developer.apple.com/forums/topics/media-technologies/media-technologies-general — exact thread URL was NOT returned, so cite cautiously as forum search snippet, not a direct thread link.
- Taqwa spec (GitHub, iOS — not macOS): https://github.com/mohamedabulgasem/taqwa/blob/HEAD/docs/superpowers/specs/2026-09-27-translation-read-aloud-design.md — "On iOS 26.2 a stop reports didFinish, not cancel." Do not generalise to macOS.
- Scriptmate (lavskiy.dev): reader wraps AVSpeechSynthesizer with 0.5s watchdog recreating a stuck synthesizer; didFinish arriving faster than 20ms/char treated as bogus. Secondary, iOS-oriented; cited as anecdotal robustness practice, not a macOS bug report.
- No Sonoma/Sequoia/Tahoe-specific chaining or voice-switching bug found in Apple docs / release notes via search. Absence of evidence, not proof of absence.
- General pitfalls documented by Apple / secondary sources:
  - System does not retain synthesizer — hold a strong reference.
  - Enqueuing the same AVSpeechUtterance instance twice throws an exception.
  - Voice must be installed; AVSpeechSynthesisVoice(identifier:) returns nil for non-installed voices (xsay research, macOS 15.x: https://github.com/serglav/xsay/blob/HEAD/docs/voice-installation-research.md). Fallback is silent/gender-matched.
  - Siri voices are not exposed to AVSpeechSynthesizer.
