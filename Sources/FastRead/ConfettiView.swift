import SwiftUI

/// Confetti burst when a read finishes (Manh 2026-12-03).
/// Mostly paper pieces, a few gold stars + a few natural twisted
/// cloth ribbons, over the congratulations + share row. Pieces shoot
/// up from the bottom like a party popper (Android-style), then fall
/// back — not a top-down fall. Hides itself after the burst.
struct ConfettiView: View {
    /// One piece: fixed random traits, position is a function of time.
    private enum Shape { case circle, rectangle, star, ribbon }

    private struct Piece {
        let x: CGFloat
        let size: CGFloat
        let color: Color
        let shape: Shape
        let delay: Double
        let duration: Double
        let sway: CGFloat
        let swaySpeed: Double
        let spin: Double
        let wavePhase: Double
        /// How high the piece shoots, as a fraction of the view height.
        let peak: CGFloat
    }

    /// Longest a piece can take (delay + flight), so the burst is done by then.
    /// Short flights (Manh 2026-12-03): the old 2.5–4.5s felt slow — a
    /// party popper shoots up fast, so pieces now fly in 1.2–2.5s.
    private static let burstSeconds: Double = 3.5

    /// No turmeric/yellow here (Manh 2026-12-03): too many
    /// yellow-family pieces made the burst look turmeric-heavy.
    private static let palette: [Color] = [
        .blue, .pink, .green, .purple, .orange, .red
    ]

    /// Gold for the stars (Manh 2026-12-03).
    private static let gold = Color(red: 0.95, green: 0.72, blue: 0.08)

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
                        // Shoot up from the bottom, then fall back (Manh 2026-12-03):
                        // a party-popper arc, not a top-down fall. The parabola
                        // peaks (arc = 1) near half the flight, ends just below
                        // the bottom edge (arc slightly negative) at t = 1.
                        let bottom = size.height + 20
                        let rise = piece.peak * size.height
                        let arc = (2.85 * t - 2.90 * t * t) / 0.7
                        let y = bottom - rise * CGFloat(arc)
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
                        switch piece.shape {
                        case .circle:
                            pieceContext.fill(Path(ellipseIn: rect), with: .color(piece.color))
                        case .rectangle:
                            pieceContext.fill(Path(rect), with: .color(piece.color))
                        case .star:
                            pieceContext.fill(Self.starPath(in: rect), with: .color(piece.color))
                        case .ribbon:
                            // Natural twisted cloth; the wave phase moves
                            // with time so it flutters while it flies.
                            let phase = piece.wavePhase + elapsed * piece.swaySpeed * 2
                            let path = Self.ribbonPath(
                                length: piece.size, amplitude: 4, phase: phase
                            )
                            pieceContext.stroke(path, with: .color(piece.color), lineWidth: 3)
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
                    let roll = Double.random(in: 0...1)
                    let shape: Shape
                    let color: Color
                    let size: CGFloat
                    let duration: Double
                    let sway: CGFloat
                    let spin: Double
                    if roll < 0.20 {
                        // Gold star (Manh 2026-12-03).
                        shape = .star
                        color = Self.gold
                        size = CGFloat.random(in: 10...16)
                        duration = Double.random(in: 1.2...2.0)
                        sway = CGFloat.random(in: 10...30)
                        spin = Double.random(in: 360...720) * (Bool.random() ? 1 : -1)
                    } else if roll < 0.40 {
                        // Natural twisted cloth ribbon (Manh 2026-12-03).
                        shape = .ribbon
                        color = Self.palette.randomElement() ?? .blue
                        size = CGFloat.random(in: 28...42)
                        duration = Double.random(in: 1.5...2.5)
                        sway = CGFloat.random(in: 20...45)
                        spin = Double.random(in: -90...90)
                    } else {
                        shape = Bool.random() ? .circle : .rectangle
                        color = Self.palette.randomElement() ?? .blue
                        size = CGFloat.random(in: 6...12)
                        duration = Double.random(in: 1.2...2.0)
                        sway = CGFloat.random(in: 10...30)
                        spin = Double.random(in: 360...720) * (Bool.random() ? 1 : -1)
                    }
                    return Piece(
                        x: CGFloat.random(in: 0...1),
                        size: size,
                        color: color,
                        shape: shape,
                        delay: Double.random(in: 0...0.6),
                        duration: duration,
                        sway: sway,
                        swaySpeed: Double.random(in: 1...3),
                        spin: spin,
                        wavePhase: Double.random(in: 0...(2 * .pi)),
                        // Shoot higher (Manh 2026-12-03): from the bottom up
                        // to at least 70% of the height, up to the top.
                        peak: CGFloat.random(in: 0.7...1.0)
                    )
                }
                // Hide after the burst so the timeline stops ticking.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.burstSeconds) {
                    burstDone = true
                }
            }
        }
    }

    /// 5-point star path inside a rect (outer radius = half the rect).
    private static func starPath(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.45
        for i in 0..<10 {
            let angle = -Double.pi / 2 + Double(i) * Double.pi / 5
            let radius = i.isMultiple(of: 2) ? outer : inner
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }

    /// Twisted cloth strip, centred on the origin, for a flying ribbon.
    /// Two mixed waves + an envelope, so it flutters like natural
    /// cloth instead of a regular spring (Manh 2026-12-03).
    private static func ribbonPath(length: CGFloat, amplitude: CGFloat, phase: Double) -> Path {
        var path = Path()
        let steps = 24
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let x = -length / 2 + length * CGFloat(t)
            // Two waves at different speeds: the mix never repeats
            // identically, so the strip never looks like a coil.
            let wave = sin(phase + t * 2 * .pi)
                + 0.45 * sin(phase * 1.6 + t * 2 * .pi * 2.3)
            // Calmer at the ends, liveliest in the middle.
            let envelope = 0.4 + 0.6 * sin(t * .pi)
            let y = amplitude * CGFloat(wave) * CGFloat(envelope)
            let point = CGPoint(x: x, y: y)
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}
