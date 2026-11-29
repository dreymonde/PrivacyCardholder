import SwiftUI

@Observable
final class FPSCounter {
    private(set) var fps: Int = 0
    private(set) var lowestFPS: Int = 0

    private var displayLink: CADisplayLink?
    private var frameCount = 0
    private var lastTimestamp: CFTimeInterval = 0
    private var recentSamples: [(value: Int, timestamp: CFTimeInterval)] = []

    init() {
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    deinit {
        displayLink?.invalidate()
    }

    @objc private func tick(_ link: CADisplayLink) {
        if lastTimestamp == 0 {
            lastTimestamp = link.timestamp
        }
        frameCount += 1
        let elapsed = link.timestamp - lastTimestamp
        if elapsed >= 0.5 {
            let sample = Int((Double(frameCount) / elapsed).rounded())
            fps = sample
            frameCount = 0
            lastTimestamp = link.timestamp

            recentSamples.append((sample, link.timestamp))
            recentSamples.removeAll { link.timestamp - $0.timestamp > 5 }
            lowestFPS = recentSamples.min(by: { $0.value < $1.value })?.value ?? sample
        }
    }
}

struct FPSCounterView: View {
    @State private var counter = FPSCounter()

    var color: Color {
        switch counter.fps {
        case 55...: .green
        case 40...: .yellow
        default:    .red
        }
    }

    var body: some View {
        VStack(spacing: 1) {
            Text("\(counter.fps) FPS")
                .foregroundStyle(color)
            Text("lo \(counter.lowestFPS)")
                .foregroundStyle(.white.opacity(0.5))
        }
        .font(.system(size: 11, weight: .semibold, design: .monospaced))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
    }
}
