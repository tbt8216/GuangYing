import SwiftUI

struct BeautyPanelView: View {
    @ObservedObject var viewModel: EditorViewModel

    @State private var activeSlimTool: SlimTool = .faceSlim

    private enum SlimTool: String, CaseIterable, Identifiable {
        case faceSlim
        case legSlim
        case waistSlim
        case armSlim

        var id: String { rawValue }

        var title: String {
            switch self {
            case .faceSlim: return "瘦脸"
            case .legSlim: return "瘦腿"
            case .waistSlim: return "瘦腰"
            case .armSlim: return "瘦手臂"
            }
        }

        var iconName: String {
            switch self {
            case .faceSlim: return "face.smiling"
            case .legSlim: return "figure.walk"
            case .waistSlim: return "figure.stand"
            case .armSlim: return "figure.arms.open"
            }
        }

        var keyPath: WritableKeyPath<ReshapeSettings, Double> {
            switch self {
            case .faceSlim: return \.faceSlim
            case .legSlim: return \.legSlim
            case .waistSlim: return \.waistSlim
            case .armSlim: return \.armSlim
            }
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            // Sub-tab bar: 美颜 / 瘦脸瘦身 / 面部重塑 / 身材塑形 / 局部去瑕
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BeautySubTab.allCases) { subTab in
                        let selected = viewModel.activeBeautySubTab == subTab
                        Button {
                            viewModel.selectBeautySubTab(subTab)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: subTab.iconName)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(subTab.title)
                                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                            }
                            .foregroundColor(selected ? .black : AppTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(selected ? AppTheme.accent : AppTheme.surface)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }

            // Active sub-tab content
            Group {
                switch viewModel.activeBeautySubTab {
                case .skin:
                    skinBeautySection
                case .slim:
                    autoSlimSection
                case .faceReshape:
                    faceReshapeSection
                case .bodyShape:
                    bodyShapeSection
                case .retouch:
                    retouchBrushSection
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 10)
    }

    // MARK: 1. 美颜（磨皮 / 美白）

    private var skinBeautySection: some View {
        VStack(spacing: 12) {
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
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(AppTheme.danger)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(AppTheme.surface)
                            .clipShape(Capsule())
                    }
                }
            }

            VStack(spacing: 10) {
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
            .padding(12)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))
        }
    }

    // MARK: 2. 瘦脸瘦身（自动模式）

    private var autoSlimSection: some View {
        let value = viewModel.editState.reshape[keyPath: activeSlimTool.keyPath]

        return VStack(spacing: 10) {
            // Top row: 背景保护开关 + 变形还原
            HStack(spacing: 10) {
                Button {
                    viewModel.toggleProtectBackground()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: viewModel.editState.reshape.protectBackground ? "shield.fill" : "shield.slash")
                            .font(.system(size: 12))
                        Text("背景保护")
                            .font(.system(size: 12, weight: .medium))
                        Text(viewModel.editState.reshape.protectBackground ? "开" : "关")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(viewModel.editState.reshape.protectBackground ? AppTheme.accent : AppTheme.surfaceElevated)
                            .foregroundColor(viewModel.editState.reshape.protectBackground ? .black : AppTheme.textSecondary)
                            .clipShape(Capsule())
                    }
                    .foregroundColor(viewModel.editState.reshape.protectBackground ? AppTheme.accent : AppTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.surface)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                if viewModel.isDetectingLandmarks {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.7).tint(AppTheme.accent)
                        Text("识别中…")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                } else {
                    Button {
                        viewModel.resetReshape()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text("变形还原")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(viewModel.editState.reshape.hasAnyWarp ? AppTheme.danger : AppTheme.textTertiary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppTheme.surface)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.editState.reshape.hasAnyWarp)
                }
            }

            // Active slim slider (轻柔自然)
            PrecisionSlider(
                title: "\(activeSlimTool.title)（自动·轻柔）",
                value: value,
                range: 0.0...1.0,
                isCentered: false,
                valueText: "\(Int((value * 100).rounded()))",
                defaultValue: 0
            ) { newVal, isEditing in
                viewModel.setReshapeValue(activeSlimTool.keyPath, value: newVal, isEditing: isEditing)
            }

            // 4 slim tool buttons
            HStack(spacing: 10) {
                ForEach(SlimTool.allCases) { tool in
                    let isSelected = activeSlimTool == tool
                    let isModified = viewModel.editState.reshape[keyPath: tool.keyPath] > 0.001
                    Button {
                        activeSlimTool = tool
                        AppTheme.hapticSelection()
                        viewModel.ensureLandmarksAndMaskIfNeeded()
                    } label: {
                        VStack(spacing: 4) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: tool.iconName)
                                    .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                    .foregroundColor(isSelected ? .black : (isModified ? AppTheme.accent : AppTheme.textPrimary))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(isSelected ? AppTheme.accent : AppTheme.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                if isModified && !isSelected {
                                    Circle()
                                        .fill(AppTheme.accent)
                                        .frame(width: 6, height: 6)
                                        .padding(4)
                                }
                            }
                            Text(tool.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 3. 面部重塑基础版（脸宽 / 下巴）

    private var faceReshapeSection: some View {
        VStack(spacing: 10) {
            reshapeHeader(title: "面部重塑（基础版）")

            VStack(spacing: 10) {
                PrecisionSlider(
                    title: "脸宽",
                    value: viewModel.editState.reshape.faceWidth,
                    range: -1.0...1.0,
                    isCentered: true,
                    valueText: String(format: "%+d", Int((viewModel.editState.reshape.faceWidth * 100).rounded())),
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setReshapeValue(\.faceWidth, value: value, isEditing: isEditing)
                }

                PrecisionSlider(
                    title: "下巴",
                    value: viewModel.editState.reshape.chinLength,
                    range: -1.0...1.0,
                    isCentered: true,
                    valueText: String(format: "%+d", Int((viewModel.editState.reshape.chinLength * 100).rounded())),
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setReshapeValue(\.chinLength, value: value, isEditing: isEditing)
                }
            }
            .padding(12)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))
        }
    }

    // MARK: 4. 身材塑形基础版（腰 / 腿）

    private var bodyShapeSection: some View {
        VStack(spacing: 10) {
            reshapeHeader(title: "身材塑形（基础版）")

            VStack(spacing: 10) {
                PrecisionSlider(
                    title: "腰部塑形",
                    value: viewModel.editState.reshape.waistShape,
                    range: -1.0...1.0,
                    isCentered: true,
                    valueText: String(format: "%+d", Int((viewModel.editState.reshape.waistShape * 100).rounded())),
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setReshapeValue(\.waistShape, value: value, isEditing: isEditing)
                }

                PrecisionSlider(
                    title: "腿部塑形",
                    value: viewModel.editState.reshape.legShape,
                    range: -1.0...1.0,
                    isCentered: true,
                    valueText: String(format: "%+d", Int((viewModel.editState.reshape.legShape * 100).rounded())),
                    defaultValue: 0
                ) { value, isEditing in
                    viewModel.setReshapeValue(\.legShape, value: value, isEditing: isEditing)
                }
            }
            .padding(12)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerMedium))
        }
    }

    private func reshapeHeader(title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppTheme.textPrimary)

            if let status = viewModel.reshapeStatusMessage {
                Text(status)
                    .font(.system(size: 10))
                    .foregroundColor(AppTheme.textTertiary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                viewModel.resetReshape()
            } label: {
                Text("变形还原")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(viewModel.editState.reshape.hasAnyWarp ? AppTheme.danger : AppTheme.textTertiary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(AppTheme.surface)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.editState.reshape.hasAnyWarp)
        }
    }

    // MARK: 5. 手画局部去瑕（去瑕笔 / 保护笔 / 大小 / 撤销 / 复位）

    private var retouchBrushSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                // Mode switch: 去瑕笔 / 保护笔
                HStack(spacing: 0) {
                    ForEach(RetouchBrushMode.allCases) { mode in
                        let selected = viewModel.retouchBrushMode == mode
                        Button {
                            viewModel.retouchBrushMode = mode
                            AppTheme.hapticSelection()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: mode.iconName)
                                    .font(.system(size: 11))
                                Text(mode.title)
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(selected ? .black : AppTheme.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(selected ? (mode == .heal ? AppTheme.accent : Color.cyan) : Color.clear)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(AppTheme.surface)
                .clipShape(Capsule())

                Spacer()

                Button {
                    viewModel.undoLastRetouchStroke()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(viewModel.editState.retouchStrokes.isEmpty ? AppTheme.textTertiary : AppTheme.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.surface)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.editState.retouchStrokes.isEmpty)

                Button {
                    viewModel.resetRetouchStrokes()
                } label: {
                    Text("复位")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(viewModel.editState.retouchStrokes.isEmpty ? AppTheme.textTertiary : AppTheme.danger)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(AppTheme.surface)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.editState.retouchStrokes.isEmpty)
            }

            PrecisionSlider(
                title: "画笔大小",
                value: viewModel.retouchBrushSize,
                range: 0.015...0.12,
                isCentered: false,
                valueText: "\(Int((viewModel.retouchBrushSize * 1000).rounded()))",
                defaultValue: 0.045
            ) { val, _ in
                viewModel.retouchBrushSize = val
            }

            Text(viewModel.retouchBrushMode == .heal ? "直接用手指在照片瑕疵处涂抹即可局部柔化修复；保护笔可保护眉眼/唇部细节。" : "用保护笔涂抹需要保持锐利的区域（如眼睛、嘴唇、发丝）。")
                .font(.system(size: 11))
                .foregroundColor(AppTheme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
