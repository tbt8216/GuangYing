import SwiftUI

struct BeautyPanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label("智能肤色美颜", systemImage: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AppTheme.textPrimary)
                Spacer()
                if !viewModel.editState.beauty.isDefault {
                    Button {
                        viewModel.resetBeauty()
                    } label: {
                        Text("重置美颜")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AppTheme.danger)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(AppTheme.surface)
                            .clipShape(Capsule())
                    }
                }
            }

            VStack(spacing: 14) {
                PrecisionSlider(
                    title: "磨皮",
                    value: viewModel.editState.beauty.smoothing,
                    range: 0.0...1.0,
                    isCentered: false,
                    valueText: "\(Int((viewModel.editState.beauty.smoothing * 100).rounded()))",
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setBeauty(.smoothing, value: value, isEditing: isEditing)
                }

                PrecisionSlider(
                    title: "美白",
                    value: viewModel.editState.beauty.whitening,
                    range: 0.0...1.0,
                    isCentered: false,
                    valueText: "\(Int((viewModel.editState.beauty.whitening * 100).rounded()))",
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setBeauty(.whitening, value: value, isEditing: isEditing)
                }
            }
            .padding(14)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))

            Text("基于 YCbCr 肤色概率蒙版，柔化瑕疵并提亮肤色，同时保留五官轮廓与发丝细节。")
                .font(.system(size: 11))
                .foregroundColor(AppTheme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
