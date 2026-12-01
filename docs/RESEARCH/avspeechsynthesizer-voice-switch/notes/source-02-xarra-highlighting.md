# Xarra — per-line utterances + highlighting (2026-09-24)
https://accessibilityupto11.com/post/2026-09-24-01/ — read 2026-12-01 via browser_open
Recent (Sep 2026) real app, iOS but same AVFoundation API.
- "Xarra speaks each transcript line as its own utterance. That makes the range from AVSpeechSynthesizerDelegate relative to the line we display"
- Code: synthesizer.speak(AVSpeechUtterance(string: line)); delegate stores willSpeakRangeOfSpeechString range in observable state, row redraws with that range applied to that line.
- Also: per-language voices via AVSpeechSynthesisVoice(language:), prefersAssistiveTechnologySettings.
- No complaint in the article about an audible gap between lines/utterances; also no measurement of gap. Do not over-claim: absence of complaint is weak evidence.
