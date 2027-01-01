import AVFoundation
import Defaults
import Foundation

/// Listening-language candidate set for auto-switch (hybrid design —
/// Manh 2026-12-12): English, the system language, the chosen source
/// and target, the current fallback, and every language with an
/// installed voice. Detection stays unconstrained; this set only
/// decides which detected languages may switch the voice.
enum ListeningLanguages {
    // Normalize a language code for candidate matching.
    static func normalized(_ code: String?) -> String? {
        guard let code else { return nil }
        let cleaned = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard !cleaned.isEmpty, cleaned != "auto" else { return nil }

        let parts = cleaned.split(separator: "-").map(String.init)
        guard let base = parts.first else { return nil }

        // Match detector codes with voice locale codes.
        switch base {
        case "zh", "yue":
            let traditional = parts.contains("hant")
                || parts.contains("hk")
                || parts.contains("tw")
                || parts.contains("mo")
            return traditional ? "zh-Hant" : "zh-Hans"
        case "pt":
            return "pt-BR"
        case "iw":
            return "he"
        case "in":
            return "id"
        case "tl":
            return "fil"
        case "no", "nn":
            return "nb"
        default:
            return base
        }
    }

    // Build the hybrid candidate set from explicit inputs.
    static func candidateSet(
        voiceLanguages: [String],
        systemLanguage: String?,
        sourceLanguage: String?,
        targetLanguage: String?,
        fallbackLanguage: String?
    ) -> Set<String> {
        var candidates: Set<String> = ["en"]

        // Add the formula languages first.
        for code in [systemLanguage, sourceLanguage, targetLanguage, fallbackLanguage] {
            if let normalized = normalized(code) {
                candidates.insert(normalized)
            }
        }

        // Add every language with an installed voice.
        for code in voiceLanguages {
            if let normalized = normalized(code) {
                candidates.insert(normalized)
            }
        }
        return candidates
    }

    // Build the core candidate tier without installed-voice extras.
    static func coreSet(
        systemLanguage: String?,
        sourceLanguage: String?,
        targetLanguage: String?,
        fallbackLanguage: String?
    ) -> Set<String> {
        candidateSet(
            voiceLanguages: [],
            systemLanguage: systemLanguage,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            fallbackLanguage: fallbackLanguage
        )
    }

    // Build the current core tier from settings.
    static func currentCore(fallbackLanguage: String) -> Set<String> {
        coreSet(
            systemLanguage: Locale.current.language.languageCode?.identifier
                ?? Locale.preferredLanguages.first,
            sourceLanguage: Defaults[.sourceLanguage],
            targetLanguage: Defaults[.targetLanguage],
            fallbackLanguage: fallbackLanguage
        )
    }

    // Apply the free Auto Switch toggle to a candidate set.
    static func effectiveCandidates(
        enabled: Bool,
        fallbackLanguage: String,
        candidates: Set<String>
    ) -> Set<String> {
        enabled ? candidates : [normalized(fallbackLanguage) ?? fallbackLanguage]
    }

    // Build the current candidate set from settings and system voices.
    static func current(fallbackLanguage: String) -> Set<String> {
        candidateSet(
            voiceLanguages: AVSpeechSynthesisVoice.speechVoices().map(\.language),
            systemLanguage: Locale.current.language.languageCode?.identifier
                ?? Locale.preferredLanguages.first,
            sourceLanguage: Defaults[.sourceLanguage],
            targetLanguage: Defaults[.targetLanguage],
            fallbackLanguage: fallbackLanguage
        )
    }
}
