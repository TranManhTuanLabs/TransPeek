# Apple Developer Documentation — AVSpeechSynthesizer / Utterance / Delegate
Read 2026-12-01 via browser_open (index/text fetch; live browser tab opened the synthesizer page but it rendered blank, so text fetch is the record).

- https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer
  - "The speech synthesizer maintains a queue of utterances that it speaks. If the synthesizer isn't speaking, calling speak(_:) begins speaking that utterance either immediately or after pausing for its preUtteranceDelay, if necessary. If the synthesizer is speaking, the synthesizer adds utterances to a queue and speaks them in the order it receives them."
  - No statement about seamless / zero-gap transitions; no gap size given.
- https://developer.apple.com/documentation/avfaudio/avspeechutterance
  - "Split a body of text into multiple utterances if you want to apply different speech parameters. For example, you can emphasize a sentence by increasing the pitch and decreasing the rate of that utterance relative to others, or you can introduce pauses between sentences by putting each into an utterance with a leading or trailing delay."
  - preUtteranceDelay: "amount of time the speech synthesizer pauses before speaking the utterance." postUtteranceDelay: "amount of time the speech synthesizer pauses after speaking an utterance before handling the next utterance in the queue."
  - Defaults are 0 (not stated on this page, but implied by the ducking Q&A quoting docs: "time between periods when either is audible will be at least the sum of the first utterance's postUtteranceDelay and the second utterance's preUtteranceDelay").
- https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer/speak(_:)
  - "Adds the utterance you specify to the speech synthesizer's queue." macOS 10.14+.
- https://developer.apple.com/documentation/avfaudio/avspeechsynthesizerdelegate/speechsynthesizer(_:willspeakrangeofspeechstring:utterance:)
  - "characterRange: The range of characters in the utterance's speechString that correspond to the unit of speech the synthesizer is about to speak." "The system calls this method once for each unit of speech in the utterance's text, which is generally a word."
- https://developer.apple.com/documentation/avfaudio/avspeechsynthesizerdelegate/speechsynthesizer(_:didfinish:)
  - "Tells the delegate when the synthesizer finishes speaking an utterance." "The system ignores the final utterance's postUtteranceDelay and calls this method immediately when speech ends."
