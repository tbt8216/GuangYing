import SwiftUI

/// Interactive brush drawing overlay aligned precisely over the displayed image rectangle.
/// Converts finger touches to normalized `[0, 1]^2` coordinates so preview and full-res export match.
struct BrushOverlayView: View {
    let imageFrame: CGRect
    let brushRadiusNormalized: CGFloat
    let strokeColor: Color
    let isProtect: Bool
    let showExistingStrokes: Bool
    let existingStrokes: [NormalizedBrushStroke]
    let onStrokeFinished: (NormalizedBrushStroke) -> Void

    @State private var currentPoints: [CGPoint] = []
    @State private var cursorLocation: CGPoint?

    var body: some View {
        let minDisplaySide = max(1, min(imageFrame.width, imageFrame.height))
        let displayDiameter = max(10, brushRadiusNormalized * minDisplaySide * 2.0)

        ZStack {
            // Optional translucent trail of existing strokes (for visual feedback while brushing)
            if showExistingStrokes {
                Canvas { context, _ in
                    for stroke in existingStrokes {
                        guard let first = stroke.points.first else { continue }
                        var path = Path()
                        path.move(to: displayPoint(from: first))
                        for p in stroke.points.dropFirst() {
                            path.addLine(to: displayPoint(from: p))
                        }
                        let lw = max(6, stroke.radius * minDisplaySide * 2.0)
                        let color = stroke.isProtect ? Color.cyan.opacity(0.32) : strokeColor.opacity(0.32)
                        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                    }
                }
                .allowsHitTesting(false)
            }

            // Live stroke being painted
            if !currentPoints.isEmpty {
                Canvas { context, _ in
                    guard let first = currentPoints.first else { return }
                    var path = Path()
                    path.move(to: displayPoint(from: first))
                    for p in currentPoints.dropFirst() {
                        path.addLine(to: displayPoint(from: p))
                    }
                    if currentPoints.count == 1 {
                        let pt = displayPoint(from: first)
                        let dot = CGRect(x: pt.x - displayDiameter * 0.5, y: pt.y - displayDiameter * 0.5, width: displayDiameter, height: displayDiameter)
                        context.fill(Path(ellipseIn: dot), with: .color(strokeColor.opacity(0.45)))
                    } else {
                        context.stroke(
                            path,
                            with: .color(strokeColor.opacity(0.45)),
                            style: StrokeStyle(lineWidth: displayDiameter, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
                .allowsHitTesting(false)
            }

            // Live brush size ring indicator
            if let cursor = cursorLocation {
                Circle()
                    .stroke(Color.white.opacity(0.95), lineWidth: 1.5)
                    .background(Circle().fill(strokeColor.opacity(0.22)))
                    .frame(width: displayDiameter, height: displayDiameter)
                    .position(cursor)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let clamped = CGPoint(
                        x: min(imageFrame.maxX, max(imageFrame.minX, value.location.x)),
                        y: min(imageFrame.maxY, max(imageFrame.minY, value.location.y))
                    )
                    cursorLocation = clamped
                    let norm = normalizedPoint(from: clamped)
                    if let last = currentPoints.last {
                        if hypot(norm.x - last.x, norm.y - last.y) > 0.004 {
                            currentPoints.append(norm)
                        }
                    } else {
                        currentPoints.append(norm)
                    }
                }
                .onEnded { _ in
                    cursorLocation = nil
                    let points = currentPoints
                    currentPoints = []
                    guard !points.isEmpty else { return }
                    let stroke = NormalizedBrushStroke(
                        points: points,
                        radius: brushRadiusNormalized,
                        isProtect: isProtect
                    )
                    onStrokeFinished(stroke)
                }
        )
    }

    private func normalizedPoint(from display: CGPoint) -> CGPoint {
        guard imageFrame.width > 0, imageFrame.height > 0 else { return .zero }
        return CGPoint(
            x: min(1, max(0, (display.x - imageFrame.minX) / imageFrame.width)),
            y: min(1, max(0, (display.y - imageFrame.minY) / imageFrame.height))
        )
    }

    private func displayPoint(from normalized: CGPoint) -> CGPoint {
        CGPoint(
            x: imageFrame.minX + normalized.x * imageFrame.width,
            y: imageFrame.minY + normalized.y * imageFrame.height
        )
    }
}
