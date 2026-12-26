import Foundation

// Purpose: VieNeu v3 Nano 11-voice roster, matching Windows exactly.
enum VieNeuVoiceCatalogue {
    // Purpose: pinned Nano model revision shown in Settings.
    static let modelVersion = "v3 Nano (58743fb)"
    // Purpose: official model page for version checking.
    static let officialURL = URL(string: "https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Nano")!

    // Purpose: full catalogue; Hữu Quân + Mỹ Duyên enabled for Speak/Read.
    static let voices: [LocalTTSVoice] = [
        voice("adam", "Adam", .south, .male, .natural, false),
        voice("ai_han", "Ái Hân", .south, .female, .news, false),
        voice("my_duyen", "Mỹ Duyên", .north, .female, .storytelling, true),
        voice("duc_tri", "Đức Trí", .north, .male, .storytelling, false),
        voice("huu_quan", "Hữu Quân", .north, .male, .news, true),
        voice("xuan_tien", "Xuân Tiên", .north, .female, .news, false),
        voice("mai_anh", "Mai Anh", .north, .female, .news, false),
        voice("truc_ly", "Trúc Ly", .north, .female, .natural, false),
        voice("anh_khoi", "Anh Khôi", .north, .male, .storytelling, false),
        voice("minh_quan", "Minh Quân", .north, .male, .natural, false),
        voice("manh_dung", "Mạnh Dũng", .north, .male, .natural, false),
    ]

    // Purpose: default voice chosen by Manh Tuan after listening.
    static var defaultVoice: LocalTTSVoice { voices.first { $0.id == "huu_quan" } ?? voices[0] }
    // Purpose: voices allowed to run Speak/Read.
    static var enabledVoices: [LocalTTSVoice] { voices.filter(\.isEnabledForSpeak) }

    // Purpose: resolve any catalogue id/name, falling back to default.
    static func resolve(_ idOrName: String?) -> LocalTTSVoice {
        voices.first { $0.id == idOrName || $0.name == idOrName } ?? defaultVoice
    }

    // Purpose: resolve only an enabled Speak voice, migrating stale values.
    static func resolveEnabled(_ idOrName: String?) -> LocalTTSVoice {
        enabledVoices.first { $0.id == idOrName || $0.name == idOrName } ?? defaultVoice
    }

    // Purpose: build one catalogue entry.
    private static func voice(_ id: String, _ name: String, _ region: LocalTTSVoice.Region,
                              _ sex: LocalTTSVoice.Sex, _ character: LocalTTSVoice.Character,
                              _ enabled: Bool) -> LocalTTSVoice {
        LocalTTSVoice(id: id, name: name, region: region, sex: sex,
                      character: character, isEnabledForSpeak: enabled)
    }
}
