import SwiftUI

/// Horizontal ruled degree dial for straightening photos (-45° ... +45°).
struct StraightenDialView: View {
    let degrees: Double
    let onChanged: (Double, Bool) -> Void

    @State private var dragStartDegrees: Double?
    @State private var lastSnappedZero = false

    private let minDeg: Double = -45.0
    private let maxDeg: Double = 45.0
    private let pixelsPerDegree: CGFloat = 7.0

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("拉直")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.textSecondary)
                Spacer()
                Text(String(format: "%+.1f°", degrees))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundColor(abs(degrees) > 0.05 ? AppTheme.accent : AppTheme.textSecondary)
                    .onTapGesture(count: 2) {
                        AppTheme.hapticLight()
                        onChanged(0, false)
                    }
            }

            GeometryReader { geo in
                let centerX = geo.size.width / 2
                let offset = CGFloat(-degrees) * pixelsPerDegree

                ZStack {
                    // Tick marks
                    Canvas { context, size in
                        let midY = size.height * 0.56
                        for deg in -45...45 {
                            let x = centerX + CGFloat(deg) * pixelsPerDegree + offset
                            guard x >= -4, x <= size.width + 4 else { continue }
                            let isMajor = deg % 15 == 0
                            let isMid = deg % 5 == 0
                            let height: CGFloat = isMajor ? 18 : (isMid ? 12 : 7)
                            let width: CGFloat = isMajor ? 1.8 : 1.0
                            let color: Color = deg == 0
                                ? AppTheme.accent
                                : (isMajor ? Color.white.opacity(0.72) : Color.white.opacity(0.28))

                            let rect = CGRect(x: x - width / 2, y: midY - height / 2, width: width, height: height)
                            context.fill(Path(rect), with: .color(color))
                        }
                    }

                    // Fixed center needle
                    RoundedRectangle(cornerRadius: 1)
                        .fill(AppTheme.accent)
                        .frame(width: 2.2, height: 24)
                        .position(x: centerX, y: geo.size.height * 0.56)

                    // Side fade masks
                    HStack {
                        LinearGradient(
                            colors: [AppTheme.panel, AppTheme.panel.opacity(0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 36)
                        Spacer()
                        LinearGradient(
                            colors: [AppTheme.panel.opacity(0), AppTheme.panel],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 36)
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if dragStartDegrees == nil {
                                dragStartDegrees = degrees
                            }
                            let start = dragStartDegrees ?? degrees
                            let deltaDeg = Double(-value.translation.width / pixelsPerDegree)
                            var next = min(maxDeg, max(minDeg, start + deltaDeg))
                            if abs(next) < 0.6 {
                                next = 0
                                if !lastSnappedZero {
                                    AppTheme.hapticSelection()
                                    lastSnappedZero = true
                                }
                            } else {
                                lastSnappedZero = false
                            }
                            onChanged(next, true)
                        }
                        .onEnded { value in
                            let start = dragStartDegrees ?? degrees
                            let deltaDeg = Double(-value.translation.width / pixelsPerDegree)
                            var next = min(maxDeg, max(minDeg, start + deltaDeg))
                            if abs(next) < 0.6 {
                                next = 0
                            }
                            dragStartDegrees = nil
                            lastSnappedZero = false
                            onChanged(next, false)
                        }
                )
            }
            .frame(height: 36)
        }
    }
}
