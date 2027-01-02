import SwiftUI
import UIKit

/// Reusable grouped filter strip with favorites (pinned star group), thumbnail previews,
/// and side-by-side 强度 / 发光 / 曝光 sliders.
struct FilterPanelView: View {
    @Binding var activeCategory: FilterCategory
    let selectedFilterID: String
    let intensity: Double
    var glow: Double = 0.0
    var exposure: Double = 0.0
    var showExtraSliders: Bool = false
    let thumbnails: [String: UIImage]
    let onSelectPreset: (FilterPreset) -> Void
    let onIntensityChanged: (Double, Bool) -> Void
    var onGlowChanged: ((Double, Bool) -> Void)? = nil
    var onExposureChanged: ((Double, Bool) -> Void)? = nil

    @ObservedObject private var favoriteStore = FavoriteFilterStore.shared

    private var displayedPresets: [FilterPreset] {
        if activeCategory == .favorites {
            return favoriteStore.favoritePresets
        }
        return FilterPreset.presets(in: activeCategory)
    }

    var body: some View {
        VStack(spacing: 11) {
            // Side-by-side sliders: 强度 | 发光 | 曝光
            if showExtraSliders {
                HStack(spacing: 10) {
                    compactSlider(
                        title: "强度",
                        value: intensity,
                        range: 0.0...1.0,
                        isCentered: false,
                        valueText: "\(Int((intensity * 100).rounded()))%",
                        defaultValue: 0.85,
                        enabled: selectedFilterID != FilterPreset.originalID,
                        onChanged: onIntensityChanged
                    )

                    compactSlider(
                        title: "发光",
                        value: glow,
                        range: 0.0...1.0,
                        isCentered: false,
                        valueText: "\(Int((glow * 100).rounded()))",
                        defaultValue: 0.0,
                        enabled: true
                    ) { val, editing in
                        onGlowChanged?(val, editing)
                    }

                    compactSlider(
                        title: "曝光",
                        value: exposure,
                        range: -1.5...1.5,
                        isCentered: true,
                        valueText: String(format: "%+.1f", exposure),
                        defaultValue: 0.0,
                        enabled: true
                    ) { val, editing in
                        onExposureChanged?(val, editing)
                    }
                }
                .padding(.horizontal, 14)
            } else if selectedFilterID != FilterPreset.originalID {
                PrecisionSlider(
                    title: "滤镜强度",
                    value: intensity,
                    range: 0.0...1.0,
                    isCentered: false,
                    valueText: "\(Int((intensity * 100).rounded()))%",
                    defaultValue: 0.85,
                    onChanged: onIntensityChanged
                )
                .padding(.horizontal, 18)
            } else {
                HStack {
                    Text("共 \(FilterPreset.allPresets.count) 款精选滤镜，点星标即可收藏")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.textSecondary)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .frame(height: 28)
            }

            // Category selector pills (收藏 pinned first)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilterCategory.allCases) { category in
                        let isSelected = activeCategory == category
                        let isFav = category == .favorites
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                activeCategory = category
                            }
                            AppTheme.hapticSelection()
                        } label: {
                            HStack(spacing: 4) {
                                if isFav {
                                    Image(systemName: isSelected ? "star.fill" : "star")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                Text(category.title)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                if isFav && !favoriteStore.favoriteIDs.isEmpty {
                                    Text("\(favoriteStore.favoriteIDs.count)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                }
                            }
                            .foregroundColor(isSelected ? .black : (isFav && !favoriteStore.favoriteIDs.isEmpty ? AppTheme.accent : AppTheme.textSecondary))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(isSelected ? AppTheme.accent : AppTheme.surface)
                            .clipShape(Capsule())
                        }
                    }

                    Text("\(displayedPresets.count) 款")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(AppTheme.textTertiary)
                        .padding(.leading, 4)
                }
                .padding(.horizontal, 14)
            }

            // Horizontal thumbnail strip
            if activeCategory == .favorites && displayedPresets.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "star")
                        .font(.system(size: 15))
                        .foregroundColor(AppTheme.accent)
                    Text("还没有收藏滤镜，点击任意滤镜左上角的星标即可置顶收藏")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 92)
                .padding(.horizontal, 18)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            filterCard(preset: .original)
                            ForEach(displayedPresets) { preset in
                                filterCard(preset: preset)
                                    .id(preset.id)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 2)
                    }
                    .onChange(of: activeCategory) { newCategory in
                        let list = newCategory == .favorites ? favoriteStore.favoritePresets : FilterPreset.presets(in: newCategory)
                        if let first = list.first {
                            withAnimation {
                                proxy.scrollTo(first.id, anchor: .leading)
                            }
                        }
                    }
                }
                .frame(height: 92)
            }
        }
        .padding(.vertical, 10)
    }

    private func compactSlider(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        isCentered: Bool,
        valueText: String,
        defaultValue: Double,
        enabled: Bool,
        onChanged: @escaping (Double, Bool) -> Void
    ) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(enabled ? AppTheme.textSecondary : AppTheme.textTertiary)
                Spacer()
                Text(valueText)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(enabled && abs(value - defaultValue) > 0.001 ? AppTheme.accent : AppTheme.textTertiary)
                    .onTapGesture(count: 2) {
                        guard enabled else { return }
                        AppTheme.hapticLight()
                        onChanged(defaultValue, false)
                    }
            }
            PrecisionSlider(
                title: nil,
                value: value,
                range: range,
                isCentered: isCentered,
                valueText: "",
                defaultValue: defaultValue,
                onChanged: onChanged
            )
            .frame(height: 26)
        }
        .opacity(enabled ? 1.0 : 0.42)
        .allowsHitTesting(enabled)
    }

    private func filterCard(preset: FilterPreset) -> some View {
        let isSelected = selectedFilterID == preset.id
        let isFavorited = favoriteStore.isFavorite(preset.id)
        let thumb = thumbnails[preset.id] ?? thumbnails[FilterPreset.originalID]

        return VStack(spacing: 6) {
            ZStack {
                // Main thumbnail tap button
                Button {
                    onSelectPreset(preset)
                } label: {
                    ZStack {
                        if let uiImage = thumb {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipped()
                        } else {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: preset.badgeHex).opacity(0.85), Color(hex: preset.badgeHex).opacity(0.35)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 64, height: 64)
                                .overlay(
                                    ProgressView()
                                        .scaleEffect(0.6)
                                        .tint(.white)
                                )
                        }

                        if isSelected && !preset.isOriginal {
                            VStack {
                                HStack {
                                    Spacer()
                                    Circle()
                                        .fill(AppTheme.accent)
                                        .frame(width: 14, height: 14)
                                        .overlay(
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 8, weight: .bold))
                                                .foregroundColor(.black)
                                        )
                                        .padding(4)
                                }
                                Spacer()
                            }
                        }
                    }
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(isSelected ? AppTheme.accent : Color.white.opacity(0.10), lineWidth: isSelected ? 2 : 0.7)
                    )
                }
                .buttonStyle(.plain)

                // Independent sibling star button (avoids nested Button conflict on SwiftUI)
                if !preset.isOriginal {
                    VStack {
                        HStack {
                            Button {
                                favoriteStore.toggle(preset.id)
                                AppTheme.hapticSelection()
                            } label: {
                                Image(systemName: isFavorited ? "star.fill" : "star")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(isFavorited ? AppTheme.accent : .white.opacity(0.9))
                                    .frame(width: 22, height: 22)
                                    .background(Color.black.opacity(isFavorited ? 0.65 : 0.42))
                                    .clipShape(Circle())
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .padding(2)
                            Spacer()
                        }
                        Spacer()
                    }
                    .frame(width: 64, height: 64)
                }
            }
            .frame(width: 64, height: 64)

            Button {
                onSelectPreset(preset)
            } label: {
                Text(preset.name)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
                    .lineLimit(1)
                    .frame(width: 68)
            }
            .buttonStyle(.plain)
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
