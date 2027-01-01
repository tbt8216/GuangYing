import SwiftUI

/// Interactive crop frame with dimmed exterior, rule-of-thirds grid, drag-to-move, and corner resizing.
struct CropOverlayView: View {
    let imageFrame: CGRect
    let cropRect: CGRect // normalized [0, 1]^2 in top-left UIKit coordinates
    let aspectRatio: CropAspectRatio
    let onCropChanged: (CGRect, Bool) -> Void

    private enum Handle {
        case move
        case topLeft
        case topRight
        case bottomLeft
        case bottomRight
    }

    @State private var activeHandle: Handle?
    @State private var dragStartRect: CGRect?
    private let minNormalizedSide: CGFloat = 0.14

    var body: some View {
        let box = pixelRect(from: cropRect)

        ZStack(alignment: .topLeading) {
            // Dimmed mask outside crop box
            Path { path in
                path.addRect(imageFrame)
                path.addRect(box)
            }
            .fill(Color.black.opacity(0.60), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)

            // Crop box interior (rule-of-thirds grid + border + move gesture)
            ZStack {
                // Rule of thirds lines
                Path { path in
                    for i in 1...2 {
                        let x = box.width * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: box.height))
                        let y = box.height * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: box.width, y: y))
                    }
                }
                .stroke(Color.white.opacity(0.45), lineWidth: 0.7)

                Rectangle()
                    .stroke(Color.white.opacity(0.95), lineWidth: 1.5)
            }
            .frame(width: box.width, height: box.height)
            .contentShape(Rectangle())
            .position(x: box.midX, y: box.midY)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        beginIfNeeded(.move)
                        guard let start = dragStartRect, imageFrame.width > 0, imageFrame.height > 0 else { return }
                        let dx = value.translation.width / imageFrame.width
                        let dy = value.translation.height / imageFrame.height
                        var next = start
                        next.origin.x = min(max(0, start.origin.x + dx), 1.0 - start.width)
                        next.origin.y = min(max(0, start.origin.y + dy), 1.0 - start.height)
                        onCropChanged(next, true)
                    }
                    .onEnded { _ in
                        finishDrag()
                    }
            )

            // Four corner L-shaped drag handles
            cornerHandle(at: CGPoint(x: box.minX, y: box.minY), xDir: 1, yDir: 1, handle: .topLeft)
            cornerHandle(at: CGPoint(x: box.maxX, y: box.minY), xDir: -1, yDir: 1, handle: .topRight)
            cornerHandle(at: CGPoint(x: box.minX, y: box.maxY), xDir: 1, yDir: -1, handle: .bottomLeft)
            cornerHandle(at: CGPoint(x: box.maxX, y: box.maxY), xDir: -1, yDir: -1, handle: .bottomRight)
        }
    }

    private func cornerHandle(at point: CGPoint, xDir: CGFloat, yDir: CGFloat, handle: Handle) -> some View {
        let arm: CGFloat = 20
        let thickness: CGFloat = 3.2

        return ZStack {
            Path { path in
                let c = CGPoint(x: 22, y: 22)
                path.move(to: CGPoint(x: c.x + arm * xDir, y: c.y))
                path.addLine(to: c)
                path.addLine(to: CGPoint(x: c.x, y: c.y + arm * yDir))
            }
            .stroke(AppTheme.accent, style: StrokeStyle(lineWidth: thickness, lineCap: .square, lineJoin: .miter))
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .position(point)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    beginIfNeeded(handle)
                    guard let start = dragStartRect, imageFrame.width > 0, imageFrame.height > 0 else { return }
                    let dx = value.translation.width / imageFrame.width
                    let dy = value.translation.height / imageFrame.height
                    let resized = computeResizedRect(start: start, handle: handle, dx: dx, dy: dy)
                    onCropChanged(resized, true)
                }
                .onEnded { _ in
                    finishDrag()
                }
        )
    }

    private func beginIfNeeded(_ handle: Handle) {
        if activeHandle == nil {
            activeHandle = handle
            dragStartRect = cropRect
        }
    }

    private func finishDrag() {
        let final = cropRect
        activeHandle = nil
        dragStartRect = nil
        onCropChanged(final, false)
    }

    private func computeResizedRect(start: CGRect, handle: Handle, dx: CGFloat, dy: CGFloat) -> CGRect {
        var minX = start.minX
        var minY = start.minY
        var maxX = start.maxX
        var maxY = start.maxY

        switch handle {
        case .topLeft:
            minX = min(max(0, start.minX + dx), start.maxX - minNormalizedSide)
            minY = min(max(0, start.minY + dy), start.maxY - minNormalizedSide)
        case .topRight:
            maxX = max(min(1, start.maxX + dx), start.minX + minNormalizedSide)
            minY = min(max(0, start.minY + dy), start.maxY - minNormalizedSide)
        case .bottomLeft:
            minX = min(max(0, start.minX + dx), start.maxX - minNormalizedSide)
            maxY = max(min(1, start.maxY + dy), start.minY + minNormalizedSide)
        case .bottomRight:
            maxX = max(min(1, start.maxX + dx), start.minX + minNormalizedSide)
            maxY = max(min(1, start.maxY + dy), start.minY + minNormalizedSide)
        case .move:
            return start
        }

        // Enforce locked aspect ratio in display pixel space
        if let targetRatio = aspectRatio.value, imageFrame.width > 0, imageFrame.height > 0 {
            let imageRatio = imageFrame.width / imageFrame.height
            let normalizedRatio = targetRatio / imageRatio // w_norm / h_norm

            var w = max(minNormalizedSide, maxX - minX)
            var h = w / normalizedRatio

            // Anchor opposite corner
            let anchorRight = (handle == .topLeft || handle == .bottomLeft)
            let anchorBottom = (handle == .topLeft || handle == .topRight)

            let maxAvailW = anchorRight ? maxX : (1.0 - minX)
            let maxAvailH = anchorBottom ? maxY : (1.0 - minY)

            if w > maxAvailW {
                w = maxAvailW
                h = w / normalizedRatio
            }
            if h > maxAvailH {
                h = maxAvailH
                w = h * normalizedRatio
            }

            // Ensure minimum side length
            if w < minNormalizedSide {
                w = minNormalizedSide
                h = w / normalizedRatio
            }
            if h < minNormalizedSide {
                h = minNormalizedSide
                w = h * normalizedRatio
            }

            let x = anchorRight ? (maxX - w) : minX
            let y = anchorBottom ? (maxY - h) : minY

            return CGRect(
                x: max(0, min(x, 1.0 - w)),
                y: max(0, min(y, 1.0 - h)),
                width: min(w, 1.0),
                height: min(h, 1.0)
            )
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func pixelRect(from normalized: CGRect) -> CGRect {
        CGRect(
            x: imageFrame.origin.x + normalized.origin.x * imageFrame.width,
            y: imageFrame.origin.y + normalized.origin.y * imageFrame.height,
            width: max(20, normalized.width * imageFrame.width),
            height: max(20, normalized.height * imageFrame.height)
        )
    }
}
