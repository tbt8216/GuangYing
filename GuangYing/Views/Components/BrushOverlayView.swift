import SwiftUI
import UIKit

/// Visual rendering layer for live/existing brush strokes & cursor ring,
/// scaled and translated identically to the zoomed photo.
struct BrushOverlayView: View {
    let imageFrame: CGRect
    let zoomScale: CGFloat
    let panOffset: CGSize
    let brushRadiusNormalized: CGFloat
    let strokeColor: Color
    let showExistingStrokes: Bool
    let existingStrokes: [NormalizedBrushStroke]
    let currentPoints: [CGPoint]
    let cursorLocation: CGPoint?

    var body: some View {
        let minDisplaySide = max(1, min(imageFrame.width, imageFrame.height)) * zoomScale
        let displayDiameter = max(10, brushRadiusNormalized * minDisplaySide * 2.0)

        ZStack {
            Color.clear

            // Optional translucent trail of existing strokes (e.g. 保护笔 regions)
            if showExistingStrokes && !existingStrokes.isEmpty {
                Canvas { context, _ in
                    for stroke in existingStrokes {
                        guard let first = stroke.points.first else { continue }
                        let lw = max(6, stroke.radius * minDisplaySide * 2.0)
                        let color = stroke.isProtect ? Color.cyan.opacity(0.35) : strokeColor.opacity(0.35)
                        if stroke.points.count == 1 {
                            let pt = displayPoint(from: first)
                            let dot = CGRect(x: pt.x - lw * 0.5, y: pt.y - lw * 0.5, width: lw, height: lw)
                            context.fill(Path(ellipseIn: dot), with: .color(color))
                        } else {
                            var path = Path()
                            path.move(to: displayPoint(from: first))
                            for p in stroke.points.dropFirst() {
                                path.addLine(to: displayPoint(from: p))
                            }
                            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                        }
                    }
                }
            }

            // Live stroke currently being painted
            if !currentPoints.isEmpty {
                Canvas { context, _ in
                    guard let first = currentPoints.first else { return }
                    if currentPoints.count == 1 {
                        let pt = displayPoint(from: first)
                        let dot = CGRect(x: pt.x - displayDiameter * 0.5, y: pt.y - displayDiameter * 0.5, width: displayDiameter, height: displayDiameter)
                        context.fill(Path(ellipseIn: dot), with: .color(strokeColor.opacity(0.50)))
                    } else {
                        var path = Path()
                        path.move(to: displayPoint(from: first))
                        for p in currentPoints.dropFirst() {
                            path.addLine(to: displayPoint(from: p))
                        }
                        context.stroke(
                            path,
                            with: .color(strokeColor.opacity(0.50)),
                            style: StrokeStyle(lineWidth: displayDiameter, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }

            // Live brush size ring indicator
            if let cursor = cursorLocation {
                Circle()
                    .stroke(Color.white.opacity(0.95), lineWidth: 1.6)
                    .background(Circle().fill(strokeColor.opacity(0.22)))
                    .frame(width: displayDiameter, height: displayDiameter)
                    .position(cursor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    private func displayPoint(from normalized: CGPoint) -> CGPoint {
        let baseX = imageFrame.minX + normalized.x * imageFrame.width
        let baseY = imageFrame.minY + normalized.y * imageFrame.height
        return CGPoint(
            x: (baseX - imageFrame.midX) * zoomScale + imageFrame.midX + panOffset.width,
            y: (baseY - imageFrame.midY) * zoomScale + imageFrame.midY + panOffset.height
        )
    }
}

/// UIKit multi-touch gesture layer providing conflict-free:
/// - 2-finger pinch-to-zoom & pan (works on ALL tabs including 局部去瑕 and 本地移除!)
/// - 1-finger smooth panning when zoomed in (normal tabs)
/// - 1-finger drawing & tapping (brush tabs)
/// - Double-tap zoom toggle (1x <-> 2.5x)
/// - Long-press original compare (non-brush tabs)
struct CanvasTouchOverlay: UIViewRepresentable {
    let isBrushMode: Bool
    let isCompareEnabled: Bool
    let onPinchChanged: (CGFloat, CGPoint) -> Void // (incrementalScale, centroidInView)
    let onPinchEnded: () -> Void
    let onPanChanged: (CGSize) -> Void            // (incrementalTranslation)
    let onDoubleTap: (CGPoint) -> Void
    let onLongPressChanged: (Bool) -> Void
    let onBrushBegan: (CGPoint) -> Void
    let onBrushMoved: (CGPoint) -> Void
    let onBrushEnded: () -> Void
    let onBrushCancelled: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        context.coordinator.setupGestures(on: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.updateGestureConfiguration()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: CanvasTouchOverlay
        private weak var pinchGR: UIPinchGestureRecognizer?
        private weak var panGR: UIPanGestureRecognizer?
        private weak var drawPanGR: UIPanGestureRecognizer?
        private weak var singleTapGR: UITapGestureRecognizer?
        private weak var doubleTapGR: UITapGestureRecognizer?
        private weak var longPressGR: UILongPressGestureRecognizer?
        private var lastPanTranslation: CGPoint = .zero
        private var lastPinchScale: CGFloat = 1.0
        private var isDrawing = false

        init(parent: CanvasTouchOverlay) {
            self.parent = parent
        }

        func setupGestures(on view: UIView) {
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            pinch.delegate = self
            view.addGestureRecognizer(pinch)
            self.pinchGR = pinch

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.delegate = self
            pan.maximumNumberOfTouches = 2
            view.addGestureRecognizer(pan)
            self.panGR = pan

            let drawPan = UIPanGestureRecognizer(target: self, action: #selector(handleDrawPan(_:)))
            drawPan.delegate = self
            drawPan.minimumNumberOfTouches = 1
            drawPan.maximumNumberOfTouches = 1
            view.addGestureRecognizer(drawPan)
            self.drawPanGR = drawPan

            let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
            doubleTap.numberOfTapsRequired = 2
            doubleTap.delegate = self
            view.addGestureRecognizer(doubleTap)
            self.doubleTapGR = doubleTap

            let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
            singleTap.numberOfTapsRequired = 1
            singleTap.require(toFail: doubleTap)
            singleTap.delegate = self
            view.addGestureRecognizer(singleTap)
            self.singleTapGR = singleTap

            let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
            longPress.minimumPressDuration = 0.28
            longPress.allowableMovement = 14
            longPress.delegate = self
            view.addGestureRecognizer(longPress)
            self.longPressGR = longPress

            updateGestureConfiguration()
        }

        func updateGestureConfiguration() {
            // In brush mode: 2 fingers pan/zoom, 1 finger paints/taps.
            // In normal mode: 1 or 2 fingers pan, 2 fingers zoom, long-press compares.
            panGR?.minimumNumberOfTouches = parent.isBrushMode ? 2 : 1
            drawPanGR?.isEnabled = parent.isBrushMode
            singleTapGR?.isEnabled = parent.isBrushMode
            longPressGR?.isEnabled = !parent.isBrushMode && parent.isCompareEnabled
        }

        // MARK: - Gesture Handlers

        @objc private func handlePinch(_ gr: UIPinchGestureRecognizer) {
            guard let view = gr.view else { return }
            switch gr.state {
            case .began:
                lastPinchScale = 1.0
                if isDrawing {
                    isDrawing = false
                    parent.onBrushCancelled()
                }
            case .changed:
                let delta = gr.scale / max(0.001, lastPinchScale)
                lastPinchScale = gr.scale
                let centroid = gr.location(in: view)
                parent.onPinchChanged(delta, centroid)
            case .ended, .cancelled, .failed:
                lastPinchScale = 1.0
                parent.onPinchEnded()
            default:
                break
            }
        }

        @objc private func handlePan(_ gr: UIPanGestureRecognizer) {
            guard let view = gr.view else { return }
            switch gr.state {
            case .began:
                lastPanTranslation = .zero
                if parent.isBrushMode && isDrawing {
                    isDrawing = false
                    parent.onBrushCancelled()
                }
            case .changed:
                let total = gr.translation(in: view)
                let delta = CGSize(width: total.x - lastPanTranslation.x, height: total.y - lastPanTranslation.y)
                lastPanTranslation = total
                parent.onPanChanged(delta)
            case .ended, .cancelled, .failed:
                lastPanTranslation = .zero
            default:
                break
            }
        }

        @objc private func handleDrawPan(_ gr: UIPanGestureRecognizer) {
            guard parent.isBrushMode, let view = gr.view else { return }
            // Abort drawing immediately if user places a second finger (switching to zoom/pan)
            if gr.numberOfTouches > 1 {
                if isDrawing {
                    isDrawing = false
                    parent.onBrushCancelled()
                }
                return
            }
            let pt = gr.location(in: view)
            switch gr.state {
            case .began:
                isDrawing = true
                parent.onBrushBegan(pt)
            case .changed:
                if isDrawing {
                    parent.onBrushMoved(pt)
                }
            case .ended:
                if isDrawing {
                    isDrawing = false
                    parent.onBrushEnded()
                }
            case .cancelled, .failed:
                if isDrawing {
                    isDrawing = false
                    parent.onBrushCancelled()
                }
            default:
                break
            }
        }

        @objc private func handleSingleTap(_ gr: UITapGestureRecognizer) {
            guard parent.isBrushMode, gr.state == .ended, let view = gr.view else { return }
            let pt = gr.location(in: view)
            parent.onBrushBegan(pt)
            parent.onBrushEnded()
        }

        @objc private func handleDoubleTap(_ gr: UITapGestureRecognizer) {
            guard gr.state == .ended, let view = gr.view else { return }
            parent.onDoubleTap(gr.location(in: view))
        }

        @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
            switch gr.state {
            case .began:
                parent.onLongPressChanged(true)
            case .ended, .cancelled, .failed:
                parent.onLongPressChanged(false)
            default:
                break
            }
        }

        // MARK: - UIGestureRecognizerDelegate

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Allow pinch + pan simultaneously (Photos / Lightroom style)
            let isPinchAndPan =
                (gestureRecognizer === pinchGR && otherGestureRecognizer === panGR) ||
                (gestureRecognizer === panGR && otherGestureRecognizer === pinchGR)
            return isPinchAndPan
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // In brush mode, wait briefly for 2-finger pinch/pan not to steal draw gestures
            if gestureRecognizer === drawPanGR && otherGestureRecognizer === doubleTapGR {
                return false
            }
            return false
        }
    }
}
