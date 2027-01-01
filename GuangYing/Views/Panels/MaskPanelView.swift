import SwiftUI

struct MaskPanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        VStack(spacing: 14) {
            if viewModel.subjectMask == nil {
                emptyMaskState
            } else {
                activeMaskControls
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var emptyMaskState: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Image(systemName: "person.and.background.dotted")
                    .font(.system(size: 32, weight: .light))
                    .foregroundColor(AppTheme.accent)
                Text("一键智能选主体")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(AppTheme.textPrimary)
                Text("自动识别画面主体生成蒙版，独立调整主体或背景的曝光与饱和度")
                    .font(.system(size: 12))
                    .foregroundColor(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }

            Button {
                viewModel.generateSmartSubjectMask()
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isGeneratingMask {
                        ProgressView()
                            .tint(.black)
                    } else {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    Text(viewModel.isGeneratingMask ? "正在识别主体…" : "智能选主体")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(AppTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(viewModel.isGeneratingMask)
        }
        .padding(.vertical, 8)
    }

    private var activeMaskControls: some View {
        let isSubject = viewModel.activeMaskTarget == .subject
        let currentExposure = isSubject ? viewModel.editState.mask.subjectExposure : viewModel.editState.mask.backgroundExposure
        let currentSaturation = isSubject ? viewModel.editState.mask.subjectSaturation : viewModel.editState.mask.backgroundSaturation

        return VStack(spacing: 12) {
            // Top controls row: target switcher + overlay toggle + invert + clear
            HStack(spacing: 8) {
                // Target switch (主体 / 背景)
                HStack(spacing: 0) {
                    ForEach(MaskTarget.allCases) { target in
                        let selected = viewModel.activeMaskTarget == target
                        Button {
                            viewModel.setMaskTarget(target)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: target.iconName)
                                    .font(.system(size: 11))
                                Text(target.title)
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundColor(selected ? .black : AppTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? (target == .subject ? AppTheme.accent : Color.cyan) : Color.clear)
                            .clipShape(Capsule())
                        }
                    }
                }
                .padding(3)
                .background(AppTheme.surface)
                .clipShape(Capsule())

                Spacer()

                // Toggle mask preview overlay
                Button {
                    viewModel.toggleMaskOverlay()
                } label: {
                    Image(systemName: viewModel.showMaskOverlay ? "eye.fill" : "eye.slash")
                        .font(.system(size: 14))
                        .foregroundColor(viewModel.showMaskOverlay ? AppTheme.accent : AppTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(viewModel.showMaskOverlay ? AppTheme.accentSoft : AppTheme.surface)
                        .clipShape(Circle())
                }

                // Invert mask
                Button {
                    viewModel.toggleInvertMask()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 14))
                        .foregroundColor(viewModel.editState.mask.invertMask ? AppTheme.accent : AppTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(viewModel.editState.mask.invertMask ? AppTheme.accentSoft : AppTheme.surface)
                        .clipShape(Circle())
                }

                // Clear mask
                Button {
                    viewModel.clearMask()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.danger)
                        .frame(width: 34, height: 34)
                        .background(AppTheme.surface)
                        .clipShape(Circle())
                }
            }

            // Exposure & Saturation sliders for active region
            VStack(spacing: 12) {
                PrecisionSlider(
                    title: "\(viewModel.activeMaskTarget.title)曝光",
                    value: currentExposure,
                    range: -2.0...2.0,
                    isCentered: true,
                    valueText: String(format: "%+.2f", currentExposure),
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setMaskExposure(value, isEditing: isEditing)
                }

                PrecisionSlider(
                    title: "\(viewModel.activeMaskTarget.title)饱和度",
                    value: currentSaturation,
                    range: -1.0...1.0,
                    isCentered: true,
                    valueText: String(format: "%+d", Int((currentSaturation * 100).rounded())),
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setMaskSaturation(value, isEditing: isEditing)
                }
            }
            .padding(12)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))

            if let hint = viewModel.maskStatusMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.success)
                    Text(hint)
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.textSecondary)
                    Spacer()
                }
            }
        }
    }
}
