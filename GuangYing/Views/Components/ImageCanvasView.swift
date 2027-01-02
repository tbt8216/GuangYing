import SwiftUI
import UIKit

/// Main canvas displaying the rendered photo with reliable UIKit multi-touch pinch-to-zoom & pan
/// on ALL editing tabs (including 局部去瑕 and 本地移除), press-and-hold original compare,
/// crop overlay, and accurate brush coordinate mapping even when zoomed in.
struct ImageCanvasView: View {
    @ObservedObject var viewModel: EditorViewModel

    @State private var zoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero

    // Active brush stroke state (normalized [0, 1]^2 points + current display cursor)
    @State private var currentStrokePoints: [CGPoint] = []
    @State private var brushCursorLocation: CGPoint?

    private let minZoom: CGFloat = 1.0
    private let maxZoom: CGFloat = 5.0

    private var isRetouchBrushActive: Bool {
        viewModel.activeTab == .beauty && viewModel.activeBeautySubTab == .retouch
    }

    private var isRemoveBrushActive: Bool {
        viewModel.activeTab == .remove
    }

    private var isBrushActive: Bool {
        isRetouchBrushActive || isRemoveBrushActive
    }

    private var isCropActive: Bool {
        viewModel.activeTab == .crop
    }

    private var activeBrushRadius: CGFloat {
        isRemoveBrushActive ? CGFloat(viewModel.removeBrushSize) : CGFloat(viewModel.retouchBrushSize)
    }

    private var activeBrushColor: Color {
        if isRemoveBrushActive { return AppTheme.danger }
        return viewModel.retouchBrushMode == .heal ? AppTheme.accent : Color.cyan
    }

    var body: some View {
        GeometryReader { geometry in
            let containerSize = geometry.size
            let image = viewModel.displayedImage
            let fitFrame = aspectFitFrame(for: image.size, in: containerSize, padding: 14)

            ZStack {
                AppTheme.background

                // Rendered photo with zoom + pan transform
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fitFrame.width, height: fitFrame.height)
                    .scaleEffect(isCropActive ? 1.0 : zoomScale)
                    .offset(isCropActive ? .zero : panOffset)
                    .position(x: fitFrame.midX, y: fitFrame.midY)
                    .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 6)

                // Visual brush stroke overlay (rendered with exact same zoom + pan transform)
                if isBrushActive {
                    BrushOverlayView(
                        imageFrame: fitFrame,
                        zoomScale: zoomScale,
                        panOffset: panOffset,
                        brushRadiusNormalized: activeBrushRadius,
                        strokeColor: activeBrushColor,
                        showExistingStrokes: isRetouchBrushActive && viewModel.retouchBrushMode == .protect,
                        existingStrokes: viewModel.editState.retouchStrokes.filter(\.isProtect),
                        currentPoints: currentStrokePoints,
                        cursorLocation: brushCursorLocation
                    )
                }

                // Multi-touch interaction layer (active on all non-crop tabs)
                if !isCropActive {
                    CanvasTouchOverlay(
                        isBrushMode: isBrushActive,
                        isCompareEnabled: viewModel.editState.hasAnyEdits,
                        onPinchChanged: { deltaScale, centroid in
                            handlePinchChanged(delta: deltaScale, centroid: centroid, fitFrame: fitFrame)
                        },
                        onPinchEnded: {
                            if zoomScale < 1.05 {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    resetZoom()
                                }
                            } else {
                                clampPan(fitFrame: fitFrame)
                            }
                        },
                        onPanChanged: { delta in
                            guard zoomScale > 1.01 else { return }
                            panOffset = CGSize(
                                width: panOffset.width + delta.width,
                                height: panOffset.height + delta.height
                            )
                            clampPan(fitFrame: fitFrame)
                        },
                        onDoubleTap: { tapPoint in
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                if zoomScale > 1.15 {
                                    resetZoom()
                                } else {
                                    let targetZoom: CGFloat = 2.5
                                    let center = CGPoint(x: fitFrame.midX, y: fitFrame.midY)
                                    panOffset = CGSize(
                                        width: (center.x - tapPoint.x) * (targetZoom - 1.0),
                                        height: (center.y - tapPoint.y) * (targetZoom - 1.0)
                                    )
                                    zoomScale = targetZoom
                                    clampPan(fitFrame: fitFrame)
                                }
                            }
                        },
                        onLongPressChanged: { isPressing in
                            if isPressing {
                                if !viewModel.isComparingOriginal {
                                    viewModel.isComparingOriginal = true
                                    AppTheme.hapticLight()
                                }
                            } else {
                                viewModel.isComparingOriginal = false
                            }
                        },
                        onBrushBegan: { pt in
                            let clamped = clampToDisplayedImage(pt, fitFrame: fitFrame)
                            brushCursorLocation = clamped
                            currentStrokePoints = [normalizedPoint(from: clamped, fitFrame: fitFrame)]
                        },
                        onBrushMoved: { pt in
                            let clamped = clampToDisplayedImage(pt, fitFrame: fitFrame)
                            brushCursorLocation = clamped
                            let norm = normalizedPoint(from: clamped, fitFrame: fitFrame)
                            if let last = currentStrokePoints.last {
                                if hypot(norm.x - last.x, norm.y - last.y) > 0.004 {
                                    currentStrokePoints.append(norm)
                                }
                            } else {
                                currentStrokePoints.append(norm)
                            }
                        },
                        onBrushEnded: {
                            brushCursorLocation = nil
                            let points = currentStrokePoints
                            currentStrokePoints = []
                            guard !points.isEmpty else { return }
                            let stroke = NormalizedBrushStroke(
                                points: points,
                                radius: activeBrushRadius,
                                isProtect: isRetouchBrushActive && viewModel.retouchBrushMode == .protect
                            )
                            if isRemoveBrushActive {
                                viewModel.commitRemovalStroke(stroke)
                            } else if isRetouchBrushActive {
                                viewModel.commitRetouchStroke(stroke)
                            }
                        },
                        onBrushCancelled: {
                            brushCursorLocation = nil
                            currentStrokePoints = []
                        }
                    )
                    .frame(width: containerSize.width, height: containerSize.height)
                }

                // Crop overlay
                if isCropActive {
                    CropOverlayView(
                        imageFrame: fitFrame,
                        cropRect: viewModel.editState.crop.normalizedRect,
                        aspectRatio: viewModel.editState.crop.aspectRatio
                    ) { newRect, isEditing in
                        viewModel.updateCropRect(newRect, isEditing: isEditing)
                    }
                }

                // Original compare badge
                if viewModel.isComparingOriginal {
                    VStack {
                        Text("原图对比中")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(AppTheme.accent)
                            .clipShape(Capsule())
                            .padding(.top, 12)
                        Spacer()
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }

                // Floating zoom reset chip (when zoomed) + mode hint + compare hold button
                if !isCropActive {
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            if viewModel.activeTab == .mask && viewModel.subjectMask != nil && viewModel.showMaskOverlay {
                                Label(
                                    viewModel.activeMaskTarget == .subject ? "主体蒙版" : "背景蒙版",
                                    systemImage: "circle.dashed.inset.filled"
                                )
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    viewModel.activeMaskTarget == .subject
                                        ? AppTheme.accent.opacity(0.85)
                                        : Color.cyan.opacity(0.85)
                                )
                                .clipShape(Capsule())
                            } else if isRetouchBrushActive {
                                Text(viewModel.retouchBrushMode == .heal ? "单指涂抹修复 · 双指缩放" : "单指保护细节 · 双指缩放")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background((viewModel.retouchBrushMode == .heal ? AppTheme.accent : Color.cyan).opacity(0.82))
                                    .clipShape(Capsule())
                            } else if isRemoveBrushActive {
                                Text("单指涂抹移除 · 双指缩放")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(AppTheme.danger.opacity(0.85))
                                    .clipShape(Capsule())
                            }

                            if zoomScale > 1.05 {
                                Button {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                        resetZoom()
                                    }
                                    AppTheme.hapticLight()
                                } label: {
                                    Text(String(format: "%.1fx", zoomScale))
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(AppTheme.surface.opacity(0.88))
                                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.6))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }

                            Spacer()

                            if viewModel.editState.hasAnyEdits {
                                compareHoldButton
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                    }
                }
            }
            .clipped()
            .onChange(of: viewModel.activeTab) { newTab in
                currentStrokePoints = []
                brushCursorLocation = nil
                if newTab == .crop {
                    resetZoom()
                }
            }
            .onChange(of: viewModel.activeBeautySubTab) { _ in
                currentStrokePoints = []
                brushCursorLocation = nil
            }
        }
    }

    private var compareHoldButton: some View {
        HStack(spacing: 4) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 13, weight: .medium))
            Text("按住对比")
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundColor(viewModel.isComparingOriginal ? .black : .white)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(viewModel.isComparingOriginal ? AppTheme.accent : AppTheme.surface.opacity(0.88))
        .overlay(
            Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6)
        )
        .clipShape(Capsule())
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !viewModel.isComparingOriginal {
                        viewModel.isComparingOriginal = true
                        AppTheme.hapticLight()
                    }
                }
                .onEnded { _ in
                    viewModel.isComparingOriginal = false
                }
        )
    }

    // MARK: - Zoom / Pan / Coordinate Mapping Helpers

    private func handlePinchChanged(delta: CGFloat, centroid: CGPoint, fitFrame: CGRect) {
        let oldScale = zoomScale
        let newScale = min(maxZoom, max(minZoom, oldScale * delta))
        let ratio = newScale / max(0.001, oldScale)

        // Keep the point under the user's fingers stationary while zooming
        let center = CGPoint(x: fitFrame.midX, y: fitFrame.midY)
        let vecX = centroid.x - center.x - panOffset.width
        let vecY = centroid.y - center.y - panOffset.height

        panOffset = CGSize(
            width: panOffset.width - vecX * (ratio - 1.0),
            height: panOffset.height - vecY * (ratio - 1.0)
        )
        zoomScale = newScale
        clampPan(fitFrame: fitFrame)
    }

    private func clampPan(fitFrame: CGRect) {
        if zoomScale <= 1.01 {
            panOffset = .zero
            return
        }
        let maxOffsetX = max(0, (fitFrame.width * zoomScale - fitFrame.width) * 0.5 + 36)
        let maxOffsetY = max(0, (fitFrame.height * zoomScale - fitFrame.height) * 0.5 + 36)
        panOffset = CGSize(
            width: min(maxOffsetX, max(-maxOffsetX, panOffset.width)),
            height: min(maxOffsetY, max(-maxOffsetY, panOffset.height))
        )
    }

    private func normalizedPoint(from displayPoint: CGPoint, fitFrame: CGRect) -> CGPoint {
        guard fitFrame.width > 0, fitFrame.height > 0 else { return .zero }
        let safeScale = max(0.001, zoomScale)
        let baseX = (displayPoint.x - panOffset.width - fitFrame.midX) / safeScale + fitFrame.midX
        let baseY = (displayPoint.y - panOffset.height - fitFrame.midY) / safeScale + fitFrame.midY
        return CGPoint(
            x: min(1.0, max(0.0, (baseX - fitFrame.minX) / fitFrame.width)),
            y: min(1.0, max(0.0, (baseY - fitFrame.minY) / fitFrame.height))
        )
    }

    private func clampToDisplayedImage(_ pt: CGPoint, fitFrame: CGRect) -> CGPoint {
        let halfW = fitFrame.width * zoomScale * 0.5
        let halfH = fitFrame.height * zoomScale * 0.5
        let cx = fitFrame.midX + panOffset.width
        let cy = fitFrame.midY + panOffset.height
        return CGPoint(
            x: min(cx + halfW, max(cx - halfW, pt.x)),
            y: min(cy + halfH, max(cy - halfH, pt.y))
        )
    }

    private func resetZoom() {
        zoomScale = 1.0
        panOffset = .zero
    }

    private func aspectFitFrame(for imageSize: CGSize, in container: CGSize, padding: CGFloat) -> CGRect {
        let availW = max(1, container.width - padding * 2)
        let availH = max(1, container.height - padding * 2)
        guard imageSize.width > 0, imageSize.height > 0 else {
            return CGRect(x: padding, y: padding, width: availW, height: availH)
        }
        let scale = min(availW / imageSize.width, availH / imageSize.height)
        let drawW = imageSize.width * scale
        let drawH = imageSize.height * scale
        let originX = (container.width - drawW) * 0.5
        let originY = (container.height - drawH) * 0.5
        return CGRect(x: originX, y: originY, width: drawW, height: drawH)
    }
}
