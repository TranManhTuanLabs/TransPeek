import Foundation

// Purpose: official online VieNeu samples before the model downloads.
enum VieNeuPreviewSamples {
    // Purpose: fixed preview sentence synthesized locally after download.
    static func sampleText(for voice: LocalTTSVoice) -> String {
        "Xin chào, đây là giọng \(voice.name) của TransPeek."
    }

    // Purpose: fetch the official sample URL from the voice page, never hardcoded.
    static func fetchOfficialSample(voice: LocalTTSVoice) async -> Data? {
        let slug = voice.id.replacingOccurrences(of: "_", with: "-")
        guard let pageURL = URL(string: "https://www.vieneu.io/giong-doc/\(slug)"),
              let (pageData, _) = try? await URLSession.shared.data(from: pageURL),
              let page = String(data: pageData, encoding: .utf8),
              let regex = try? NSRegularExpression(
                pattern: #"https://www\.vieneu\.io/api/tts/voices/[^\"'\s]+/sample[^\"'\s]*"#),
              let match = regex.firstMatch(in: page, range: NSRange(page.startIndex..., in: page)),
              let range = Range(match.range, in: page),
              let sampleURL = URL(string: String(page[range]).replacingOccurrences(of: "&amp;", with: "&")),
              let (audio, _) = try? await URLSession.shared.data(from: sampleURL)
        else { return nil }
        return audio
    }
}
