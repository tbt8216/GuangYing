import SwiftUI
import UIKit

enum AppTheme {
    // Deep studio obsidian palette (Lightroom / VSCO / Xingtu inspired)
    static let background = Color(red: 0.055, green: 0.055, blue: 0.065)
    static let panel = Color(red: 0.09, green: 0.09, blue: 0.105)
    static let surface = Color(red: 0.14, green: 0.14, blue: 0.16)
    static let surfaceElevated = Color(red: 0.19, green: 0.19, blue: 0.215)
    static let border = Color.white.opacity(0.08)

    // Warm golden amber accent
    static let accent = Color(red: 0.96, green: 0.725, blue: 0.26)
    static let accentSoft = Color(red: 0.96, green: 0.725, blue: 0.26).opacity(0.18)

    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.60, green: 0.60, blue: 0.64)
    static let textTertiary = Color(red: 0.42, green: 0.42, blue: 0.46)

    static let danger = Color(red: 0.95, green: 0.35, blue: 0.35)
    static let success = Color(red: 0.28, green: 0.80, blue: 0.52)

    static let cornerSmall: CGFloat = 8
    static let cornerMedium: CGFloat = 12
    static let cornerLarge: CGFloat = 18

    static func hapticLight() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func hapticSelection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func hapticSuccess() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func hapticError() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    /// Reads the physical foreground window's safe area insets and height as a fallback
    /// when SwiftUI collapses safe areas inside `fullScreenCover`.
    static var windowMetrics: (safeArea: UIEdgeInsets, height: CGFloat) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let keyWindow = activeScene?.windows.first(where: \.isKeyWindow) ?? activeScene?.windows.first
        return (keyWindow?.safeAreaInsets ?? .zero, keyWindow?.bounds.height ?? 0)
    }
}
