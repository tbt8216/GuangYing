import SwiftUI

struct ExportSheetView: View {
    @ObservedObject var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let outSize = viewModel.currentOutputPixelSize
        let origSize = viewModel.originalPixelSize

        NavigationStack {
            VStack(spacing: 20) {
                // Resolution summary card
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "photo.badge.checkmark")
                            .font(.system(size: 20))
                            .foregroundColor(AppTheme.accent)
                        Text("导出尺寸")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(AppTheme.textPrimary)
                        Spacer()
                        Text("\(Int(outSize.width)) × \(Int(outSize.height)) px")
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .foregroundColor(AppTheme.accent)
                    }

                    Divider().background(AppTheme.border)

                    Toggle(isOn: $viewModel.exportOptions.preserveOriginalSize) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("原图尺寸导出")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(AppTheme.textPrimary)
                            Text("关闭后长边将限制为 2048 px（原图 \(Int(origSize.width)) × \(Int(origSize.height)) px）")
                                .font(.system(size: 12))
                                .foregroundColor(AppTheme.textSecondary)
                        }
                    }
                    .tint(AppTheme.accent)
                }
                .padding(16)
                .background(AppTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))

                // Format & Quality card
                VStack(spacing: 14) {
                    HStack {
                        Text("图片格式")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(AppTheme.textPrimary)
                        Spacer()
                        Picker("格式", selection: $viewModel.exportOptions.format) {
                            ForEach(ExportFormat.allCases) { format in
                                Text(format.title).tag(format)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 150)
                    }

                    if viewModel.exportOptions.format == .jpeg {
                        Divider().background(AppTheme.border)
                        PrecisionSlider(
                            title: "JPEG 画质",
                            value: viewModel.exportOptions.jpegQuality,
                            range: 0.70...1.0,
                            isCentered: false,
                            valueText: "\(Int((viewModel.exportOptions.jpegQuality * 100).rounded()))%",
                            defaultValue: 0.94
                        ) { value, _ in
                            viewModel.exportOptions.jpegQuality = value
                        }
                    }
                }
                .padding(16)
                .background(AppTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))

                // Summary of applied edits
                HStack(spacing: 10) {
                    summaryPill(
                        label: viewModel.editState.selectedFilterID == FilterPreset.originalID ? "无滤镜" : viewModel.editState.selectedPreset.name,
                        active: viewModel.editState.selectedFilterID != FilterPreset.originalID
                    )
                    summaryPill(
                        label: viewModel.editState.adjustments.isDefault ? "无调整" : "已调整",
                        active: !viewModel.editState.adjustments.isDefault
                    )
                    summaryPill(
                        label: viewModel.editState.beauty.isDefault ? "无美颜" : "已美颜",
                        active: !viewModel.editState.beauty.isDefault
                    )
                    summaryPill(
                        label: viewModel.editState.mask.hasAdjustments ? "主体调色" : "无蒙版",
                        active: viewModel.editState.mask.hasAdjustments
                    )
                }

                Spacer()

                // Primary export action
                Button {
                    viewModel.exportToPhotoLibrary()
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.isExporting {
                            ProgressView()
                                .tint(.black)
                        } else {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        Text(viewModel.isExporting ? "正在渲染保存…" : "保存到相册")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(AppTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(viewModel.isExporting)
            }
            .padding(20)
            .background(AppTheme.panel.ignoresSafeArea())
            .navigationTitle("导出照片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                    .foregroundColor(AppTheme.textSecondary)
                    .disabled(viewModel.isExporting)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func summaryPill(label: String, active: Bool) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(active ? AppTheme.accent : AppTheme.textTertiary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(active ? AppTheme.accentSoft : AppTheme.surface)
            .clipShape(Capsule())
    }
}
