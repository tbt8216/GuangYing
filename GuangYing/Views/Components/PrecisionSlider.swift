import SwiftUI

/// Lightroom / VSCO style precision slider supporting centered (bipolar) and linear (unipolar) modes.
struct PrecisionSlider: View {
    let title: String?
    let value: Double
    let range: ClosedRange<Double>
    let isCentered: Bool
    let valueText: String
    let defaultValue: Double
    let onChanged: (Double, Bool) -> Void // (newValue, isEditing)

    @State private var isDragging = false
    @State private var lastSnappedZero = false

    init(
        title: String? = nil,
        value: Double,
        range: ClosedRange<Double>,
        isCentered: Bool = false,
        valueText: String,
        defaultValue: Double = 0,
        onChanged: @escaping (Double, Bool) -> Void
    ) {
        self.title = title
        self.value = value
        self.range = range
        self.isCentered = isCentered
        self.valueText = valueText
        self.defaultValue = defaultValue
        self.onChanged = onChanged
    }

    var body: some View {
        VStack(spacing: 8) {
            if title != nil || !valueText.isEmpty {
                HStack {
                    if let title = title {
                        Text(title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                    Spacer()
                    Text(valueText)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundColor(abs(value - defaultValue) > 0.001 ? AppTheme.accent : AppTheme.textSecondary)
                        .onTapGesture(count: 2) {
                            AppTheme.hapticLight()
                            onChanged(defaultValue, false)
                        }
                }
            }

            GeometryReader { geometry in
                let width = max(1, geometry.size.width)
                let thumbDiameter: CGFloat = isDragging ? 22 : 18
                let usableWidth = max(1, width - thumbDiameter)
                let progress = normalizedProgress(for: value)
                let thumbX = progress * usableWidth + thumbDiameter / 2
                let centerX = normalizedProgress(for: 0) * usableWidth + thumbDiameter / 2

                ZStack(alignment: .leading) {
                    // Inactive track
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .frame(height: 3)

                    // Active fill track
                    if isCentered {
                        let startX = min(centerX, thumbX)
                        let fillWidth = max(0, abs(thumbX - centerX))
                        Capsule()
                            .fill(AppTheme.accent)
                            .frame(width: fillWidth, height: 3)
                            .offset(x: startX)

                        // Center tick notch
                        Rectangle()
                            .fill(Color.white.opacity(0.55))
                            .frame(width: 1.5, height: 9)
                            .offset(x: centerX - 0.75)
                    } else {
                        Capsule()
                            .fill(AppTheme.accent)
                            .frame(width: max(0, thumbX), height: 3)
                    }

                    // Thumb
                    Circle()
                        .fill(Color.white)
                        .frame(width: thumbDiameter, height: thumbDiameter)
                        .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 1)
                        .overlay(
                            Circle()
                                .stroke(isDragging ? AppTheme.accent : Color.clear, lineWidth: 2)
                        )
                        .position(x: thumbX, y: geometry.size.height / 2)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging {
                                isDragging = true
                            }
                            let clampedX = min(max(gesture.location.x - thumbDiameter / 2, 0), usableWidth)
                            let fraction = clampedX / usableWidth
                            var newValue = range.lowerBound + Double(fraction) * (range.upperBound - range.lowerBound)

                            // Gentle magnetic snap to zero on centered sliders
                            if isCentered && abs(newValue) < (range.upperBound - range.lowerBound) * 0.018 {
                                newValue = 0
                                if !lastSnappedZero {
                                    AppTheme.hapticSelection()
                                    lastSnappedZero = true
                                }
                            } else {
                                lastSnappedZero = false
                            }

                            onChanged(newValue, true)
                        }
                        .onEnded { gesture in
                            let clampedX = min(max(gesture.location.x - thumbDiameter / 2, 0), usableWidth)
                            let fraction = clampedX / usableWidth
                            var newValue = range.lowerBound + Double(fraction) * (range.upperBound - range.lowerBound)
                            if isCentered && abs(newValue) < (range.upperBound - range.lowerBound) * 0.018 {
                                newValue = 0
                            }
                            isDragging = false
                            lastSnappedZero = false
                            onChanged(newValue, false)
                        }
                )
            }
            .frame(height: 28)
        }
    }

    private func normalizedProgress(for val: Double) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        let clamped = min(max(val, range.lowerBound), range.upperBound)
        return CGFloat((clamped - range.lowerBound) / span)
    }
}
