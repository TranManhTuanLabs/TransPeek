# First-synthesis / warm-up latency measurements
Read 2026-12-01 via browser_open / search.

- Next Notes, 2026-10-22, macOS 27.2 (26B5091g), M3: https://next-notes.com/benchmarks/2026-10-22-tts-apple-native/
  - Warm median first generated PCM 8.98 ms (5 back-to-back runs); first synthesis after preparation 1039.27 ms (n=1). Caveat on page: generated PCM, not speaker output.
- Next Notes, 2026-09-13, macOS 26.5.2, M3: https://next-notes.com/benchmarks/2026-09-13-tts-apple/
  - Warm median 201.8 ms first generated PCM; first trial 450.3 ms.
- apple-llm README (macOS 26/27, Apple Silicon): https://github.com/jagdishpal02000/apple-llm/blob/HEAD/README.md (lines 1010-1061)
  - "A new synthesizer costs 300ms before its first buffer; a reused one, 10ms." But reusing one with a per-request delegate crashed with SIGSEGV because a queued callback outlived its delegate; one delegate lives as long as the process.
  - "Word offsets restart with each segment." (for write/render path)
  - "A zero-length buffer does not mean the end of the speech. AVSpeechSynthesizer.write emits them between segments... Only didFinish means done."
  - "macOS can cancel speech on its own... fires didCancel within 0.1s and says nothing."
- Pushling TTS research (GitHub, compiled 2026-03-14, macOS): https://github.com/xelanull/pushling/blob/HEAD/docs/archive/TTS-RESEARCH.md
  - Latency ~50-150 ms (default/enhanced), ~200-400 ms (premium voices).
- No source found that measures the inter-utterance gap for speak() queue specifically, same-voice vs different-voice.
