import PhotosUI
import SwiftUI
import UIKit

struct HomeView: View {
    @State private var singlePickerItem: PhotosPickerItem?
    @State private var batchPickerItems: [PhotosPickerItem] = []

    @State private var isLoadingPhotos = false
    @State private var loadingText = "正在读取照片…"
    @State private var loadErrorMessage: String?
    @State private var showErrorAlert = false

    @State private var selectedSingleImage: UIImage?
    @State private var selectedBatchImages: [UIImage] = []
    @State private var showSingleEditor = false
    @State private var showBatchEditor = false

    var body: some View {
        NavigationStack {
            ZStack {
                // Subtle obsidian studio background gradient
                LinearGradient(
                    colors: [
                        Color(red: 0.085, green: 0.075, blue: 0.065),
                        AppTheme.background,
                        AppTheme.background
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    Spacer()

                    // Brand emblem & title
                    VStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.99, green: 0.80, blue: 0.36),
                                            Color(red: 0.86, green: 0.56, blue: 0.16)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 82, height: 82)
                                .shadow(color: AppTheme.accent.opacity(0.32), radius: 22, x: 0, y: 10)

                            Image(systemName: "aperture")
                                .font(.system(size: 40, weight: .semibold))
                                .foregroundColor(.black.opacity(0.88))
                        }

                        VStack(spacing: 6) {
                            Text("光影")
                                .font(.system(size: 38, weight: .bold, design: .rounded))
                                .foregroundColor(AppTheme.textPrimary)
                                .tracking(4)

                            Text("简洁专业的手机修图工作室")
                                .font(.system(size: 14))
                                .foregroundColor(AppTheme.textSecondary)
                        }
                    }

                    Spacer().frame(height: 44)

                    // Feature highlights grid
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 12
                    ) {
                        featureCard(icon: "camera.filters", title: "36 款精选滤镜", subtitle: "胶片 · 风景 · 人像 · 夜景")
                        featureCard(icon: "slider.horizontal.3", title: "10 项专业调色", subtitle: "曝光 · 色温 · 颗粒 · 暗角")
                        featureCard(icon: "sparkles", title: "自然人像美颜", subtitle: "智能肤色磨皮与美白")
                        featureCard(icon: "person.and.background.dotted", title: "AI 智能选主体", subtitle: "主体背景独立调光调色")
                    }
                    .padding(.horizontal, 24)

                    Spacer()

                    // Action buttons
                    VStack(spacing: 12) {
                        PhotosPicker(
                            selection: $singlePickerItem,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            HStack(spacing: 10) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 17, weight: .semibold))
                                Text("从相册选择照片")
                                    .font(.system(size: 16, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(AppTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 15))
                        }

                        PhotosPicker(
                            selection: $batchPickerItems,
                            maxSelectionCount: 20,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            HStack(spacing: 10) {
                                Image(systemName: "square.stack.3d.up")
                                    .font(.system(size: 16, weight: .medium))
                                Text("批量选图套同一滤镜（最多 20 张）")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundColor(AppTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(AppTheme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 15)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 15))
                        }

                        Text("支持原图尺寸无损导出 · 全程本地处理保护隐私")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textTertiary)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }

                // Loading HUD overlay
                if isLoadingPhotos {
                    ZStack {
                        Color.black.opacity(0.62).ignoresSafeArea()
                        VStack(spacing: 14) {
                            ProgressView()
                                .scaleEffect(1.2)
                                .tint(AppTheme.accent)
                            Text(loadingText)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 22)
                        .background(AppTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            .onChange(of: singlePickerItem) { newItem in
                guard let newItem = newItem else { return }
                loadSinglePhoto(from: newItem)
            }
            .onChange(of: batchPickerItems) { newItems in
                guard !newItems.isEmpty else { return }
                loadBatchPhotos(from: newItems)
            }
            .fullScreenCover(isPresented: $showSingleEditor, onDismiss: {
                selectedSingleImage = nil
            }) {
                if let image = selectedSingleImage {
                    EditorView(image: image)
                }
            }
            .fullScreenCover(isPresented: $showBatchEditor, onDismiss: {
                selectedBatchImages = []
            }) {
                if !selectedBatchImages.isEmpty {
                    BatchEditorView(images: selectedBatchImages)
                }
            }
            .alert("无法读取照片", isPresented: $showErrorAlert) {
                Button("好的", role: .cancel) {}
            } message: {
                Text(loadErrorMessage ?? "请重试")
            }
        }
    }

    private func featureCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(AppTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AppTheme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppTheme.panel)
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cornerMedium)
                .stroke(AppTheme.border, lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))
    }

    private func loadSinglePhoto(from item: PhotosPickerItem) {
        isLoadingPhotos = true
        loadingText = "正在读取照片…"
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let uiImage = ImageProcessor.normalizedImage(from: data) else {
                    throw PhotoExportError.renderFailed
                }
                self.singlePickerItem = nil
                self.selectedSingleImage = uiImage
                self.isLoadingPhotos = false
                self.showSingleEditor = true
            } catch {
                self.singlePickerItem = nil
                self.isLoadingPhotos = false
                self.loadErrorMessage = "无法加载所选照片，请确认格式受支持。"
                self.showErrorAlert = true
            }
        }
    }

    private func loadBatchPhotos(from items: [PhotosPickerItem]) {
        isLoadingPhotos = true
        loadingText = "正在读取 \(items.count) 张照片…"
        Task {
            var loaded: [UIImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let uiImage = ImageProcessor.normalizedImage(from: data) {
                    loaded.append(uiImage)
                }
            }
            self.batchPickerItems = []
            self.isLoadingPhotos = false

            if loaded.isEmpty {
                self.loadErrorMessage = "未能加载所选照片，请重试。"
                self.showErrorAlert = true
            } else if loaded.count == 1, let only = loaded.first {
                self.selectedSingleImage = only
                self.showSingleEditor = true
            } else {
                self.selectedBatchImages = loaded
                self.showBatchEditor = true
            }
        }
    }
}
