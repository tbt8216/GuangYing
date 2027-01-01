import SwiftUI
import UIKit

struct BatchEditorView: View {
    @StateObject private var viewModel: BatchEditorViewModel
    @Environment(\.dismiss) private var dismiss

    init(images: [UIImage]) {
        _viewModel = StateObject(wrappedValue: BatchEditorViewModel(images: images))
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        GeometryReader { screenProxy in
            let metrics = AppTheme.windowMetrics
            let globalFrame = screenProxy.frame(in: .global)
            let extraTop = max(0, metrics.safeArea.top - max(0, globalFrame.minY))
            let bottomGap = metrics.height > 0 ? max(0, metrics.height - globalFrame.maxY) : screenProxy.safeAreaInsets.bottom
            let extraBottom = max(0, metrics.safeArea.bottom - bottomGap)

            ZStack {
                VStack(spacing: 0) {
                    // Top toolbar (kept safely below status bar / Dynamic Island)
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(AppTheme.textPrimary)
                                .frame(width: 38, height: 38)
                                .background(AppTheme.surface)
                                .clipShape(Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        VStack(spacing: 2) {
                            Text("批量套滤镜")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(AppTheme.textPrimary)
                            Text("已选 \(viewModel.includedCount) / \(viewModel.items.count) 张 · \(viewModel.selectedPreset.name)")
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.textSecondary)
                        }

                        Spacer()

                        Button {
                            viewModel.exportAll()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.system(size: 13, weight: .bold))
                                Text("保存")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(viewModel.includedCount > 0 ? AppTheme.accent : AppTheme.surface)
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.includedCount == 0 || viewModel.isExporting)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, max(8, extraTop + 6))
                    .padding(.bottom, 10)
                    .background(AppTheme.background)
                    .zIndex(5)

                    // Batch photos preview grid
                    ScrollView {
                        LazyVGrid(columns: gridColumns, spacing: 10) {
                            ForEach(viewModel.items) { item in
                                batchPhotoCell(item)
                            }
                        }
                        .padding(14)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Bottom panel: export option strip + reusable filter panel
                    VStack(spacing: 0) {
                        Divider().background(AppTheme.border)

                        HStack(spacing: 12) {
                            Toggle(isOn: $viewModel.preserveOriginalSize) {
                                Text("原图尺寸导出")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(AppTheme.textPrimary)
                            }
                            .tint(AppTheme.accent)

                            Picker("格式", selection: $viewModel.exportFormat) {
                                ForEach(ExportFormat.allCases) { fmt in
                                    Text(fmt.title).tag(fmt)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 116)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)

                        Divider().background(AppTheme.border)

                        FilterPanelView(
                            activeCategory: $viewModel.activeFilterCategory,
                            selectedFilterID: viewModel.selectedFilterID,
                            intensity: viewModel.filterIntensity,
                            thumbnails: viewModel.filterThumbnails,
                            onSelectPreset: { viewModel.selectFilter($0) },
                            onIntensityChanged: { value, _ in
                                viewModel.setIntensity(value)
                            }
                        )
                        .padding(.bottom, max(8, extraBottom))
                    }
                    .background(AppTheme.panel.ignoresSafeArea(edges: .bottom))
                }

                // Export progress HUD
                if viewModel.isExporting {
                    ZStack {
                        Color.black.opacity(0.68).ignoresSafeArea()
                        VStack(spacing: 16) {
                            ProgressView(value: Double(viewModel.exportedCount), total: Double(max(1, viewModel.totalExportCount)))
                                .progressViewStyle(.linear)
                                .tint(AppTheme.accent)
                                .frame(width: 210)
                            Text("正在导出 \(viewModel.exportedCount) / \(viewModel.totalExportCount) 张…")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(24)
                        .background(AppTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            .frame(width: screenProxy.size.width, height: screenProxy.size.height)
            .background(AppTheme.background.ignoresSafeArea())
        }
        .alert("批量导出完成", isPresented: $viewModel.showCompletionAlert) {
            Button("继续调整", role: .cancel) {}
            Button("返回首页") {
                dismiss()
            }
        } message: {
            Text(viewModel.completionMessage ?? "")
        }
        .alert("需要相册写入权限", isPresented: $viewModel.showPermissionAlert) {
            Button("取消", role: .cancel) {}
            Button("前往设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } message: {
            Text("请在系统设置中允许「光影」添加照片到相册。")
        }
        .preferredColorScheme(.dark)
    }

    private func batchPhotoCell(_ item: BatchPhotoItem) -> some View {
        let preview = item.renderedPreview ?? item.previewImage
        return ZStack(alignment: .topTrailing) {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
                .frame(height: 122)
                .frame(maxWidth: .infinity)
                .clipped()
                .opacity(item.isIncluded ? 1.0 : 0.35)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(item.isIncluded ? AppTheme.accent.opacity(0.85) : Color.white.opacity(0.1), lineWidth: item.isIncluded ? 1.8 : 0.8)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .onTapGesture {
                    viewModel.toggleInclude(for: item.id)
                }

            Button {
                viewModel.toggleInclude(for: item.id)
            } label: {
                Image(systemName: item.isIncluded ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(item.isIncluded ? AppTheme.accent : .white.opacity(0.75))
                    .background(Circle().fill(Color.black.opacity(0.45)))
            }
            .padding(6)
        }
    }
}
