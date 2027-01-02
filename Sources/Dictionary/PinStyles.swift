import SwiftUI

/// Pin style catalogue (2027-01-02): fill/unfill per style, decor only.
enum PinStyleCatalogue {
    // Style 1 gray, Style 2 blue, Style 3 turmeric (nghệ/cam).
    static let style1Gray = Color.gray
    static let style2Blue = Color.blue
    static let style3Turmeric = Color.orange
    // Background shapes: square (gray pin) / circle (turmeric pin).
    enum BackgroundShape { case square, circle }
}

/// Decor pin row: 4 styles, needle tilted right 30° (main pin is -30° left).
struct PinDecorRow: View {
    let pinned: Bool
    var body: some View {
        HStack(spacing: 6) {
            decor(color: PinStyleCatalogue.style1Gray, shape: .square)
            decor(color: PinStyleCatalogue.style2Blue, shape: .square)
            decor(color: PinStyleCatalogue.style3Turmeric, shape: .circle)
            // Style 4 mix: turmeric pin + its circle; unpin gray fill, pin turmeric fill.
            Image(systemName: "pin.fill")
                .foregroundStyle(pinned ? PinStyleCatalogue.style3Turmeric : PinStyleCatalogue.style1Gray)
                .rotationEffect(.degrees(30))
                .padding(4)
                .background(Color.orange.opacity(0.12), in: Circle())
        }
        .accessibilityHidden(true)
    }
    // One decor pin in a style colour/shape.
    private func decor(color: Color, shape: PinStyleCatalogue.BackgroundShape) -> some View {
        Image(systemName: pinned ? "pin.fill" : "pin")
            .foregroundStyle(color)
            .rotationEffect(.degrees(30))
            .padding(4)
            .background {
                if shape == .circle {
                    Circle().fill(color.opacity(0.12))
                } else {
                    RoundedRectangle(cornerRadius: 4).fill(color.opacity(0.12))
                }
            }
    }
}
