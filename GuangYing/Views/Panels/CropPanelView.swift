import SwiftUI

struct CropPanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        VStack(spacing: 14) {
            // Straighten ruled dial (-45° ... +45°)
            StraightenDialView(degrees: viewModel.editState.crop.straightenDegrees) { deg, isEditing in
                viewModel.setStraightenDegrees(deg, isEditing: isEditing)
            }
            .padding(.horizontal, 18)

            // Aspect ratio selector pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CropAspectRatio.allCases) { ratio in
                        let isSelected = viewModel.editState.crop.aspectRatio == ratio
                        Button {
                            viewModel.selectAspectRatio(ratio)
                        } label: {
                            Text(ratio.title)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                .foregroundColor(isSelected ? .black : AppTheme.textPrimary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 7)
                                .background(isSelected ? AppTheme.accent : AppTheme.surface)
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 18)
            }

            // Rotate / Flip / Reset buttons
            HStack(spacing: 10) {
                geometryButton(icon: "rotate.left", title: "左转") {
                    viewModel.rotateCounterClockwise()
                }
                geometryButton(icon: "rotate.right", title: "右转") {
                    viewModel.rotateClockwise()
                }
                geometryButton(
                    icon: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                    title: "水平翻转",
                    active: viewModel.editState.crop.flipHorizontal
                ) {
                    viewModel.toggleFlipHorizontal()
                }
                geometryButton(
                    icon: "arrow.up.and.down.righttriangle.up.righttriangle.down",
                    title: "垂直翻转",
                    active: viewModel.editState.crop.flipVertical
                ) {
                    viewModel.toggleFlipVertical()
                }
                geometryButton(
                    icon: "arrow.counterclockwise",
                    title: "还原",
                    tint: viewModel.editState.crop.isDefault ? AppTheme.textTertiary : AppTheme.danger
                ) {
                    viewModel.resetCrop()
                }
                .disabled(viewModel.editState.crop.isDefault)
            }
            .padding(.horizontal, 18)
        }
        .padding(.vertical, 10)
    }

    private func geometryButton(
        icon: String,
        title: String,
        active: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let color = tint ?? (active ? AppTheme.accent : AppTheme.textPrimary)
        return Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(color)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(active ? AppTheme.accentSoft : AppTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(active ? AppTheme.accent.opacity(0.6) : AppTheme.border, lineWidth: 0.8)
                    )
                Text(title)
                    .font(.system(size: 11))
                    .foregroundColor(active ? AppTheme.accent : AppTheme.textSecondary)
            }
        }
        .buttonStyle(.plain)
    }
}
