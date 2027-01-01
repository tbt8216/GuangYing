import SwiftUI
import UIKit

/// Reusable grouped filter strip with thumbnail previews and intensity slider.
struct FilterPanelView: View {
    @Binding var activeCategory: FilterCategory
    let selectedFilterID: String
    let intensity: Double
    let thumbnails: [String: UIImage]
    let onSelectPreset: (FilterPreset) -> Void
    let onIntensityChanged: (Double, Bool) -> Void

    var body: some View {
        VStack(spacing: 12) {
            // Intensity slider (visible when a preset is selected)
            if selectedFilterID != FilterPreset.originalID {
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
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                HStack {
                    Text("共 \(FilterPreset.allPresets.count) 款精选滤镜，点击缩略图预览效果")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.textSecondary)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .frame(height: 28)
            }

            // Category selector pills
            HStack(spacing: 8) {
                ForEach(FilterCategory.allCases) { category in
                    let isSelected = activeCategory == category
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            activeCategory = category
                        }
                        AppTheme.hapticSelection()
                    } label: {
                        Text(category.title)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundColor(isSelected ? .black : AppTheme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(isSelected ? AppTheme.accent : AppTheme.surface)
                            .clipShape(Capsule())
                    }
                }
                Spacer()
                Text("\(FilterPreset.presets(in: activeCategory).count) 款")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(AppTheme.textTertiary)
            }
            .padding(.horizontal, 18)

            // Horizontal thumbnail strip
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        filterCard(preset: .original)
                        ForEach(FilterPreset.presets(in: activeCategory)) { preset in
                            filterCard(preset: preset)
                                .id(preset.id)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 2)
                }
                .onChange(of: activeCategory) { newCategory in
                    if let first = FilterPreset.presets(in: newCategory).first {
                        withAnimation {
                            proxy.scrollTo(first.id, anchor: .leading)
                        }
                    }
                }
            }
            .frame(height: 92)
        }
        .padding(.vertical, 10)
    }

    private func filterCard(preset: FilterPreset) -> some View {
        let isSelected = selectedFilterID == preset.id
        let thumb = thumbnails[preset.id] ?? thumbnails[FilterPreset.originalID]

        return Button {
            onSelectPreset(preset)
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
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
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(isSelected ? AppTheme.accent : Color.white.opacity(0.10), lineWidth: isSelected ? 2 : 0.7)
                )

                Text(preset.name)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
                    .lineLimit(1)
                    .frame(width: 68)
            }
        }
        .buttonStyle(.plain)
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
