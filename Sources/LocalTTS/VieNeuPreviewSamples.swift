import Foundation

// Purpose: official online VieNeu samples before the model downloads.
enum VieNeuPreviewSamples {
    // Purpose: fixed preview sentence synthesized locally after download.
    static func sampleText(for voice: LocalTTSVoice) -> String {
        "Xin chào, đây là giọng \(voice.name) của TransPeek."
    }

    // Purpose: fetch the official sample URL from the voice page, never hardcoded.
    static func fetchOfficialSample(voice: LocalTTSVoice) async -> Data? {
        // Purpose: Adam's official page slug differs from its catalogue id.
        let slug = voice.id == "adam" ? "adam-2" : voice.id.replacingOccurrences(of: "_", with: "-")
        guard let pageURL = URL(string: "https://www.vieneu.io/giong-doc/\(slug)"),
              let (pageData, pageResponse) = try? await URLSession.shared.data(from: pageURL),
              (pageResponse as? HTTPURLResponse)?.statusCode == 200,
              let page = String(data: pageData, encoding: .utf8),
              // Purpose: voice pages now use a relative sample path, not absolute.
              let regex = try? NSRegularExpression(
                pattern: #"(?:https://www\.vieneu\.io)?/api/tts/voices/[^\"'\s]+/sample[^\"'\s]*"#),
              let match = regex.firstMatch(in: page, range: NSRange(page.startIndex..., in: page)),
              let range = Range(match.range, in: page),
              let sampleURL = URL(string: String(page[range]).replacingOccurrences(of: "&amp;", with: "&"),
                                  relativeTo: pageURL)?.absoluteURL,
              let (audio, audioResponse) = try? await URLSession.shared.data(from: sampleURL),
              (audioResponse as? HTTPURLResponse)?.statusCode == 200,
              !audio.isEmpty
        else { return nil }
        return audio
    }
}
