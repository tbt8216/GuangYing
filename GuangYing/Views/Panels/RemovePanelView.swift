import SwiftUI

struct RemovePanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Label("本地移除", systemImage: "bandage")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AppTheme.textPrimary)

                if viewModel.isProcessingInpaint {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.7).tint(AppTheme.accent)
                        Text("填补中…")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                } else if !viewModel.editState.removalStrokes.isEmpty {
                    Text("已修补 \(viewModel.editState.removalStrokes.count) 处")
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.accent)
                }

                Spacer()

                Button {
                    viewModel.undoLastRemovalStroke()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(viewModel.editState.removalStrokes.isEmpty ? AppTheme.textTertiary : AppTheme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(AppTheme.surface)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.editState.removalStrokes.isEmpty)

                Button {
                    viewModel.resetRemovalStrokes()
                } label: {
                    Text("复位")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(viewModel.editState.removalStrokes.isEmpty ? AppTheme.textTertiary : AppTheme.danger)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(AppTheme.surface)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.editState.removalStrokes.isEmpty)
            }

            VStack(spacing: 10) {
                PrecisionSlider(
                    title: "画笔大小",
                    value: viewModel.removeBrushSize,
                    range: 0.02...0.14,
                    isCentered: false,
                    valueText: "\(Int((viewModel.removeBrushSize * 1000).rounded()))",
                    defaultValue: 0.055
                ) { val, _ in
                    viewModel.removeBrushSize = val
                }
            }
            .padding(12)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))

            Text("在画面上涂抹小物体、杂物或路人，松手后自动使用周围像素进行本地扩散填补（全程不联网，适合中小面积物体）。")
                .font(.system(size: 11))
                .foregroundColor(AppTheme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
