import Foundation

// VieNeu v3 Turbo preset voices (SDK 3.7.1, verified 2026-12-21 from
// the official model card): all 23 ship, Apache-2.0 including the
// preset assets. Temporary default Minh Quân until Manh listens and
// picks another. Never add the v2 pack (CC BY-NC) here.
enum VieNeuVoiceCatalogue {
    // Pinned SDK version this roster was taken from; the roster
    // changes between versions, so updates ride with app releases.
    static let sdkVersion = "3.7.1"

    // The full 23-voice preset list: name, region, sex, character.
    static let voices: [LocalTTSVoice] = [
        voice("Anh Khôi", .north, .male, .storytelling),
        voice("Mai Anh", .north, .female, .news),
        voice("Minh Quân", .north, .male, .natural),
        voice("Minh Đức", .north, .male, .news),
        voice("Mạnh Dũng", .north, .male, .natural),
        voice("Ngọc Huyền", .north, .female, .natural),
        voice("Ngọc Linh", .north, .female, .storytelling),
        voice("Phạm Tuyên", .north, .male, .natural),
        voice("Quỳnh Anh", .north, .female, .storytelling),
        voice("Thanh Bình", .north, .male, .storytelling),
        voice("Trúc Ly", .north, .female, .natural),
        voice("Xuân Vĩnh", .north, .male, .natural),
        voice("Đoan Trang", .north, .female, .natural),
        voice("Ngọc Trân", .central, .female, .natural),
        voice("Quang Sơn", .central, .male, .natural),
        voice("Adam", .south, .male, .natural),
        voice("Kim Thanh", .south, .female, .storytelling),
        voice("Minh Triết", .south, .male, .news),
        voice("Mỹ Duyên", .south, .female, .storytelling),
        voice("Thái Sơn", .south, .male, .storytelling),
        voice("Thùy Dung", .south, .female, .news),
        voice("Thục Đoan", .south, .female, .storytelling),
        voice("Đức Trí", .south, .male, .storytelling),
    ]

    // Temporary default voice, upstream's own default too.
    static var defaultVoice: LocalTTSVoice {
        voices.first { $0.name == "Minh Quân" } ?? voices[0]
    }

    // Builds one catalogue entry; the name is also the stable id.
    private static func voice(
        _ name: String,
        _ region: LocalTTSVoice.Region,
        _ sex: LocalTTSVoice.Sex,
        _ character: LocalTTSVoice.Character
    ) -> LocalTTSVoice {
        LocalTTSVoice(id: name, name: name, region: region, sex: sex, character: character)
    }
}
