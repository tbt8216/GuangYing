import SwiftUI
import UIKit

/// Main canvas displaying the rendered photo with pinch-to-zoom, compare mode, and optional crop overlay.
struct ImageCanvasView: View {
    @ObservedObject var viewModel: EditorViewModel

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero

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
                    .scaleEffect(viewModel.activeTab == .crop ? 1.0 : zoomScale)
                    .offset(viewModel.activeTab == .crop ? .zero : panOffset)
                    .position(x: fitFrame.midX, y: fitFrame.midY)
                    .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 6)
                    .gesture(zoomGesture, including: viewModel.activeTab == .crop ? .none : .all)
                    .simultaneousGesture(panGesture, including: (viewModel.activeTab == .crop || zoomScale <= 1.01) ? .none : .all)
                    .onTapGesture(count: 2) {
                        guard viewModel.activeTab != .crop else { return }
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            resetZoom()
                        }
                    }

                if viewModel.activeTab == .crop {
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
                if newTab == .crop {
                    resetZoom()
                }
            }
        }
    }

    private var compareHoldButton: some View {
        HStack(spacing: 4) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 13, weight: .medium))
            Text("对比")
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
