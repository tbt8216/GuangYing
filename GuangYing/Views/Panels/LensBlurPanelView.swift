import SwiftUI

struct LensBlurPanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("镜头模糊", systemImage: "camera.aperture")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AppTheme.textPrimary)

                if viewModel.isGeneratingMask {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.7).tint(AppTheme.accent)
                        Text("识别主体中…")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                } else if viewModel.subjectMask != nil {
                    Text("主体清晰 · 背景虚化")
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.success)
                }

                Spacer()

                if !viewModel.editState.lensBlur.isDefault {
                    Button {
                        viewModel.resetLensBlur()
                    } label: {
                        Text("还原")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(AppTheme.danger)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(AppTheme.surface)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 12) {
                PrecisionSlider(
                    title: "模糊度",
                    value: viewModel.editState.lensBlur.intensity,
                    range: 0.0...1.0,
                    isCentered: false,
                    valueText: "\(Int((viewModel.editState.lensBlur.intensity * 100).rounded()))%",
                    defaultValue: 0
                ) { val, isEditing in
                    viewModel.setLensBlurIntensity(val, isEditing: isEditing)
                }

                PrecisionSlider(
                    title: "光斑柔和度",
                    value: viewModel.editState.lensBlur.bokehBoost,
                    range: 0.0...1.0,
                    isCentered: false,
                    valueText: "\(Int((viewModel.editState.lensBlur.bokehBoost * 100).rounded()))%",
                    defaultValue: 0.25
                ) { val, isEditing in
                    viewModel.setLensBlurBokeh(val, isEditing: isEditing)
                }
            }
            .padding(12)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))

            if viewModel.subjectMask == nil && !viewModel.isGeneratingMask {
                Button {
                    viewModel.generateSmartSubjectMask(showOverlayAfter: false, silent: false)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 13, weight: .semibold))
                        Text("一键识别主体并开启景深")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(AppTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            } else {
                Text("本地圆形光斑景深算法（CIDiscBlur），自动保护主体边缘清晰。")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
