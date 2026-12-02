import SwiftUI

/// Confetti burst when a read finishes (Manh 2026-12-03).
/// Falling paper pieces over the congratulations + share row.
/// Shown when the read completes, hides itself after the burst.
struct ConfettiView: View {
    /// One piece: fixed random traits, position is a function of time.
    private struct Piece {
        let x: CGFloat
        let size: CGFloat
        let color: Color
        let isCircle: Bool
        let delay: Double
        let duration: Double
        let sway: CGFloat
        let swaySpeed: Double
        let spin: Double
    }

    /// Longest a piece can take (delay + fall), so the burst is done by then.
    private static let burstSeconds: Double = 5.0

    private static let palette: [Color] = [
        Color(red: 0.78, green: 0.50, blue: 0.05),
        .blue, .pink, .green, .purple, .orange, .yellow, .red
    ]

    @State private var pieces: [Piece] = []
    @State private var burstDone = false
    @State private var start = Date()

    var body: some View {
        if !burstDone {
            // Periodic ticks (not .animation): the timeline must advance
            // on its own in the Full window — .animation only redrew
            // after a re-render (a font-size swipe), so the confetti
            // stayed invisible until then (Manh 2026-12-03).
            TimelineView(.periodic(from: Date(), by: 1.0 / 60.0)) { timeline in
                Canvas { context, size in
                    let elapsed = timeline.date.timeIntervalSince(start)
                    for piece in pieces {
                        let t = (elapsed - piece.delay) / piece.duration
                        guard t >= 0, t <= 1 else { continue }
                        let y = -20 + CGFloat(t) * (size.height + 40)
                        let x = piece.x * size.width
                            + piece.sway * CGFloat(sin(elapsed * piece.swaySpeed))
                        var pieceContext = context
                        pieceContext.opacity = t > 0.8 ? (1 - t) / 0.2 : 1
                        pieceContext.translateBy(x: x, y: y)
                        pieceContext.rotate(by: .degrees(piece.spin * t))
                        let rect = CGRect(
                            x: -piece.size / 2, y: -piece.size / 2,
                            width: piece.size, height: piece.size
                        )
                        if piece.isCircle {
                            pieceContext.fill(Path(ellipseIn: rect), with: .color(piece.color))
                        } else {
                            pieceContext.fill(Path(rect), with: .color(piece.color))
                        }
                    }
                }
            }
            // Fill the overlay area: the Canvas has no intrinsic size,
            // so without this it can end up zero-sized and invisible.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .onAppear {
                start = Date()
                pieces = (0..<90).map { _ in
                    Piece(
                        x: CGFloat.random(in: 0...1),
                        size: CGFloat.random(in: 6...12),
                        color: Self.palette.randomElement() ?? .blue,
                        isCircle: Bool.random(),
                        delay: Double.random(in: 0...0.6),
                        duration: Double.random(in: 2.5...4.0),
                        sway: CGFloat.random(in: 10...30),
                        swaySpeed: Double.random(in: 1...3),
                        spin: Double.random(in: 360...720) * (Bool.random() ? 1 : -1)
                    )
                }
                // Hide after the burst so the timeline stops ticking.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.burstSeconds) {
                    burstDone = true
                }
            }
        }
    }
}
