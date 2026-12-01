import SwiftUI

/// Winamp-style scrolling title: scrolls only when the text doesn't fit.
struct MarqueeText: View {
    let text: String
    var font: Font = .system(size: 13, weight: .semibold)
    var active = true                       // scrolls only while music plays (saves CPU when paused)
    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @State private var atEnd = false

    private var overflow: CGFloat { max(textWidth - boxWidth, 0) }

    var body: some View {
        // The empty colour fixes the layout size; the (possibly wider) text is only an overlay,
        // so a long title can never push the video or the window layout around.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 18)
            .background(GeometryReader { g in
                Color.clear.onAppear { boxWidth = g.size.width }
                    .onChange(of: g.size.width) { _, w in boxWidth = w }
            })
            .overlay(alignment: .leading) {
                Text(text).font(font).fixedSize()
                    .background(GeometryReader { g in Color.clear.onAppear { textWidth = g.size.width } })
                    .offset(x: atEnd ? -overflow : 0)
            }
            .clipped()
            .id(text)
            .task(id: "\(Int(overflow))-\(active)") { await restart() }
    }

    /// One long ping-pong animation instead of redrawing the view every frame.
    private func restart() async {
        withTransaction(Transaction(animation: nil)) { atEnd = false }
        guard active, overflow > 1 else { return }
        try? await Task.sleep(for: .milliseconds(1200))
        guard !Task.isCancelled else { return }
        withAnimation(.linear(duration: Double(overflow) / 30).repeatForever(autoreverses: true)) { atEnd = true }
    }
}

/// Decorative spectrum bars (YouTube doesn't expose real audio data).
struct Visualizer: View {
    let active: Bool
    private let bars = 24

    var body: some View {
        Group {
            if active {
                TimelineView(.animation(minimumInterval: 1 / 15)) { ctx in
                    barsView(t: ctx.date.timeIntervalSinceReferenceDate)
                }
            } else {
                barsView(t: nil)          // static and free: nothing redraws while paused
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func barsView(t: Double?) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<bars, id: \.self) { i in
                let x = Double(i)
                let v = t.map { 0.25 + 0.75 * abs(sin($0 * (2.2 + x * 0.37) + x) * cos($0 * 1.3 + x * 0.9)) } ?? 0.08
                RoundedRectangle(cornerRadius: 1)
                    .fill(LinearGradient(colors: [.green, .yellow, .orange], startPoint: .bottom, endPoint: .top))
                    .frame(height: 16 * v)
            }
        }
        .frame(height: 16, alignment: .bottom)
    }
}
