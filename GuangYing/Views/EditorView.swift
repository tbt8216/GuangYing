import SwiftUI
import UIKit

struct EditorView: View {
    @StateObject private var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showDiscardAlert = false

    init(image: UIImage) {
        _viewModel = StateObject(wrappedValue: EditorViewModel(originalImage: image))
    }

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
                    topBar
                        .padding(.top, extraTop)
                        .background(AppTheme.background)
                        .zIndex(5)

                    // Photo canvas
                    ImageCanvasView(viewModel: viewModel)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Active tool panel
                    VStack(spacing: 0) {
                        Divider().background(AppTheme.border)

                        Group {
                            switch viewModel.activeTab {
                            case .filter:
                                FilterPanelView(
                                    activeCategory: $viewModel.activeFilterCategory,
                                    selectedFilterID: viewModel.editState.selectedFilterID,
                                    intensity: viewModel.editState.filterIntensity,
                                    glow: viewModel.editState.filterGlow,
                                    exposure: viewModel.editState.filterExposure,
                                    showExtraSliders: true,
                                    thumbnails: viewModel.filterThumbnails,
                                    onSelectPreset: { viewModel.selectFilter($0) },
                                    onIntensityChanged: { value, editing in
                                        viewModel.setFilterIntensity(value, isEditing: editing)
                                    },
                                    onGlowChanged: { value, editing in
                                        viewModel.setFilterGlow(value, isEditing: editing)
                                    },
                                    onExposureChanged: { value, editing in
                                        viewModel.setFilterExposure(value, isEditing: editing)
                                    }
                                )
                            case .adjust:
                                AdjustPanelView(viewModel: viewModel)
                            case .crop:
                                CropPanelView(viewModel: viewModel)
                            case .beauty:
                                BeautyPanelView(viewModel: viewModel)
                            case .lensBlur:
                                LensBlurPanelView(viewModel: viewModel)
                            case .remove:
                                RemovePanelView(viewModel: viewModel)
                            case .mask:
                                MaskPanelView(viewModel: viewModel)
                            }
                        }
                        .frame(minHeight: 196, alignment: .center)

                        Divider().background(AppTheme.border)

                        // Bottom 5-tab bar
                        bottomTabBar
                            .padding(.bottom, extraBottom)
                    }
                    .background(AppTheme.panel.ignoresSafeArea(edges: .bottom))
                }

                // Floating toast message
                if let message = viewModel.toastMessage {
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: viewModel.toastIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .foregroundColor(viewModel.toastIsError ? AppTheme.danger : AppTheme.success)
                            Text(message)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(AppTheme.surfaceElevated.opacity(0.96))
                        .overlay(
                            Capsule().stroke(AppTheme.border, lineWidth: 0.8)
                        )
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)
                        .padding(.top, extraTop + 58)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(10)
                }
            }
            .frame(width: screenProxy.size.width, height: screenProxy.size.height)
            .background(AppTheme.background.ignoresSafeArea())
        }
        .sheet(isPresented: $viewModel.showExportSheet) {
            ExportSheetView(viewModel: viewModel)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .alert("放弃当前编辑？", isPresented: $showDiscardAlert) {
            Button("继续修图", role: .cancel) {}
            Button("放弃并返回", role: .destructive) {
                dismiss()
            }
        } message: {
            Text("返回后未导出的修改将不会被保留。")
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

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                if viewModel.editState.hasAnyEdits {
                    showDiscardAlert = true
                } else {
                    dismiss()
                }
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

            // Undo / Redo / Reset group
            HStack(spacing: 4) {
                Button {
                    viewModel.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(viewModel.canUndo ? AppTheme.textPrimary : AppTheme.textTertiary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canUndo)

                Button {
                    viewModel.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(viewModel.canRedo ? AppTheme.textPrimary : AppTheme.textTertiary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canRedo)

                Button {
                    viewModel.resetAllEdits()
                } label: {
                    Text("还原")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(viewModel.editState.hasAnyEdits ? AppTheme.textSecondary : AppTheme.textTertiary)
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.editState.hasAnyEdits)
            }
            .background(AppTheme.surface)
            .clipShape(Capsule())

            Spacer()

            // Export button
            Button {
                viewModel.showExportSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 13, weight: .bold))
                    Text("导出")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(AppTheme.accent)
                .clipShape(Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(AppTheme.background)
    }

    // MARK: - Bottom Tab Bar (Scrollable 7 tools)

    private var bottomTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(EditorTab.allCases) { tab in
                    let isSelected = viewModel.activeTab == tab
                    Button {
                        viewModel.selectTab(tab)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.iconName)
                                .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                            Text(tab.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
                        .frame(minWidth: 56)
                        .padding(.vertical, 10)
                        .overlay(alignment: .top) {
                            if isSelected {
                                Capsule()
                                    .fill(AppTheme.accent)
                                    .frame(width: 24, height: 2.5)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
        }
    }
}
