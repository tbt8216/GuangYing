import SwiftUI

struct AdjustPanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        let active = viewModel.activeAdjustment
        let currentValue = viewModel.editState.adjustments[active]

        VStack(spacing: 12) {
            // Lightroom-style 快速操作 one-tap bar (自动曝光 / 白平衡 / 去雾 / 轻度美颜)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Text("快速操作")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AppTheme.textTertiary)
                        .padding(.trailing, 2)

                    ForEach(QuickActionType.allCases) { action in
                        Button {
                            viewModel.applyQuickAction(action)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: action.iconName)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(action.title)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundColor(AppTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppTheme.accentSoft)
                            .overlay(
                                Capsule().stroke(AppTheme.accent.opacity(0.35), lineWidth: 0.7)
                            )
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }

            // Active adjustment slider + quick reset
            VStack(spacing: 6) {
                HStack {
                    Label(active.title, systemImage: active.iconName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(AppTheme.textPrimary)

                    if abs(currentValue) > 0.001 {
                        Button {
                            viewModel.resetAdjustment(active)
                        } label: {
                            Text("重置")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(AppTheme.textSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(AppTheme.surface)
                                .clipShape(Capsule())
                        }
                    }

                    Spacer()

                    Text(active.displayString(for: currentValue))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundColor(abs(currentValue) > 0.001 ? AppTheme.accent : AppTheme.textSecondary)
                }

                PrecisionSlider(
                    title: nil,
                    value: currentValue,
                    range: active.range,
                    isCentered: active.isCentered,
                    valueText: "",
                    defaultValue: 0
                ) { newValue, isEditing in
                    viewModel.setAdjustment(active, value: newValue, isEditing: isEditing)
                }
            }
            .padding(.horizontal, 18)

            // Horizontal selector for all 10 adjustment tools
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(AdjustmentParameter.allCases) { param in
                        let isSelected = viewModel.activeAdjustment == param
                        let isModified = abs(viewModel.editState.adjustments[param]) > 0.001

                        Button {
                            viewModel.activeAdjustment = param
                            AppTheme.hapticSelection()
                        } label: {
                            VStack(spacing: 6) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: param.iconName)
                                        .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                                        .foregroundColor(isSelected ? .black : (isModified ? AppTheme.accent : AppTheme.textPrimary))
                                        .frame(width: 48, height: 48)
                                        .background(isSelected ? AppTheme.accent : AppTheme.surface)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(isModified && !isSelected ? AppTheme.accent.opacity(0.6) : AppTheme.border, lineWidth: 1)
                                        )

                                    if isModified && !isSelected {
                                        Circle()
                                            .fill(AppTheme.accent)
                                            .frame(width: 7, height: 7)
                                            .offset(x: -5, y: 5)
                                    }
                                }

                                Text(param.title)
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    if !viewModel.editState.adjustments.isDefault {
                        Button {
                            viewModel.resetAllAdjustments()
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundColor(AppTheme.danger)
                                    .frame(width: 48, height: 48)
                                    .background(AppTheme.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(AppTheme.danger.opacity(0.35), lineWidth: 1)
                                    )

                                Text("全部重置")
                                    .font(.system(size: 11))
                                    .foregroundColor(AppTheme.danger)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
        }
        .padding(.vertical, 12)
    }
}
