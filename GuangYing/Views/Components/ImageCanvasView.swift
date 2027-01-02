import SwiftUI
import UIKit

/// Main canvas displaying the rendered photo with pinch-to-zoom, press-and-hold original compare,
/// crop overlay, and brush overlays for 局部去瑕 and 本地移除.
struct ImageCanvasView: View {
    @ObservedObject var viewModel: EditorViewModel

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero

    private var isRetouchBrushActive: Bool {
        viewModel.activeTab == .beauty && viewModel.activeBeautySubTab == .retouch
    }

    private var isRemoveBrushActive: Bool {
        viewModel.activeTab == .remove
    }

    private var isOverlayInteractionActive: Bool {
        viewModel.activeTab == .crop || isRetouchBrushActive || isRemoveBrushActive
    }

    var body: some View {
        GeometryReader { geometry in
            let containerSize = geometry.size
            let image = viewModel.displayedImage
            let fitFrame = aspectFitFrame(for: image.size, in: containerSize, padding: 14)

            ZStack {
                AppTheme.background

                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fitFrame.width, height: fitFrame.height)
                    .scaleEffect(isOverlayInteractionActive ? 1.0 : zoomScale)
                    .offset(isOverlayInteractionActive ? .zero : panOffset)
                    .position(x: fitFrame.midX, y: fitFrame.midY)
                    .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 6)
                    .gesture(zoomGesture, including: isOverlayInteractionActive ? .none : .all)
                    .simultaneousGesture(panGesture, including: (isOverlayInteractionActive || zoomScale <= 1.01) ? .none : .all)
                    .simultaneousGesture(
                        canvasCompareGesture,
                        including: (isOverlayInteractionActive || !viewModel.editState.hasAnyEdits || zoomScale > 1.02) ? .none : .all
                    )
                    .onTapGesture(count: 2) {
                        guard !isOverlayInteractionActive else { return }
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            resetZoom()
                        }
                    }

                // Crop overlay
                if viewModel.activeTab == .crop {
                    CropOverlayView(
                        imageFrame: fitFrame,
                        cropRect: viewModel.editState.crop.normalizedRect,
                        aspectRatio: viewModel.editState.crop.aspectRatio
                    ) { newRect, isEditing in
                        viewModel.updateCropRect(newRect, isEditing: isEditing)
                    }
                }

                // Brush overlay for 手画局部去瑕 (去瑕笔 / 保护笔)
                if isRetouchBrushActive {
                    BrushOverlayView(
                        imageFrame: fitFrame,
                        brushRadiusNormalized: CGFloat(viewModel.retouchBrushSize),
                        strokeColor: viewModel.retouchBrushMode == .heal ? AppTheme.accent : Color.cyan,
                        isProtect: viewModel.retouchBrushMode == .protect,
                        showExistingStrokes: viewModel.retouchBrushMode == .protect,
                        existingStrokes: viewModel.editState.retouchStrokes.filter(\.isProtect)
                    ) { stroke in
                        viewModel.commitRetouchStroke(stroke)
                    }
                }

                // Brush overlay for 本地移除
                if isRemoveBrushActive {
                    BrushOverlayView(
                        imageFrame: fitFrame,
                        brushRadiusNormalized: CGFloat(viewModel.removeBrushSize),
                        strokeColor: AppTheme.danger,
                        isProtect: false,
                        showExistingStrokes: false,
                        existingStrokes: []
                    ) { stroke in
                        viewModel.commitRemovalStroke(stroke)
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

                // Floating compare & mask indicator bar at bottom-right
                if viewModel.activeTab != .crop {
                    VStack {
                        Spacer()
                        HStack {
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
                                Text(viewModel.retouchBrushMode == .heal ? "涂抹瑕疵修复" : "涂抹保护细节")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background((viewModel.retouchBrushMode == .heal ? AppTheme.accent : Color.cyan).opacity(0.82))
                                    .clipShape(Capsule())
                            } else if isRemoveBrushActive {
                                Text("涂抹需移除物体")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(AppTheme.danger.opacity(0.85))
                                    .clipShape(Capsule())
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
            .onChange(of: viewModel.activeTab) { _ in
                if isOverlayInteractionActive {
                    resetZoom()
                }
            }
            .onChange(of: viewModel.activeBeautySubTab) { _ in
                if isOverlayInteractionActive {
                    resetZoom()
                }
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

    private var canvasCompareGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.25)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                switch value {
                case .second(true, _):
                    if !viewModel.isComparingOriginal {
                        viewModel.isComparingOriginal = true
                        AppTheme.hapticLight()
                    }
                default:
                    break
                }
            }
            .onEnded { _ in
                viewModel.isComparingOriginal = false
            }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let next = min(4.0, max(1.0, lastZoomScale * value))
                zoomScale = next
                if next <= 1.01 {
                    panOffset = .zero
                    lastPanOffset = .zero
                }
            }
            .onEnded { _ in
                if zoomScale < 1.05 {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        resetZoom()
                    }
                } else {
                    lastZoomScale = zoomScale
                }
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                panOffset = CGSize(
                    width: lastPanOffset.width + value.translation.width,
                    height: lastPanOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                lastPanOffset = panOffset
            }
    }

    private func resetZoom() {
        zoomScale = 1.0
        lastZoomScale = 1.0
        panOffset = .zero
        lastPanOffset = .zero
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
