import CoreGraphics
import Foundation

// MARK: - Editor Tool Tabs

enum EditorTab: String, CaseIterable, Identifiable {
    case filter
    case adjust
    case crop
    case beauty
    case lensBlur
    case remove
    case mask

    var id: String { rawValue }

    var title: String {
        switch self {
        case .filter: return "滤镜"
        case .adjust: return "调整"
        case .crop: return "裁剪"
        case .beauty: return "美颜"
        case .lensBlur: return "虚化"
        case .remove: return "移除"
        case .mask: return "主体"
        }
    }

    var iconName: String {
        switch self {
        case .filter: return "camera.filters"
        case .adjust: return "slider.horizontal.3"
        case .crop: return "crop.rotate"
        case .beauty: return "sparkles"
        case .lensBlur: return "camera.aperture"
        case .remove: return "bandage"
        case .mask: return "person.and.background.dotted"
        }
    }
}

// MARK: - Beauty Sub-Tabs

enum BeautySubTab: String, CaseIterable, Identifiable {
    case skin
    case slim
    case faceReshape
    case bodyShape
    case retouch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .skin: return "美颜"
        case .slim: return "瘦脸瘦身"
        case .faceReshape: return "面部重塑"
        case .bodyShape: return "身材塑形"
        case .retouch: return "局部去瑕"
        }
    }

    var iconName: String {
        switch self {
        case .skin: return "sparkle"
        case .slim: return "figure.stand"
        case .faceReshape: return "face.smiling"
        case .bodyShape: return "figure.arms.open"
        case .retouch: return "paintbrush.pointed"
        }
    }
}

// MARK: - Basic Adjustment Tools

enum AdjustmentParameter: String, CaseIterable, Identifiable {
    case exposure
    case contrast
    case saturation
    case highlights
    case shadows
    case temperature
    case tint
    case sharpen
    case grain
    case vignette

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exposure: return "曝光"
        case .contrast: return "对比度"
        case .saturation: return "饱和度"
        case .highlights: return "高光"
        case .shadows: return "阴影"
        case .temperature: return "色温"
        case .tint: return "色调"
        case .sharpen: return "锐化"
        case .grain: return "颗粒"
        case .vignette: return "暗角"
        }
    }

    var iconName: String {
        switch self {
        case .exposure: return "sun.max"
        case .contrast: return "circle.lefthalf.filled"
        case .saturation: return "drop.halffull"
        case .highlights: return "sun.max.circle"
        case .shadows: return "moon.circle"
        case .temperature: return "thermometer.medium"
        case .tint: return "eyedropper.halffull"
        case .sharpen: return "triangle"
        case .grain: return "circle.dotted"
        case .vignette: return "viewfinder.circle"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .exposure: return -2.0...2.0
        case .sharpen, .grain, .vignette: return 0.0...1.0
        default: return -1.0...1.0
        }
    }

    var isCentered: Bool {
        switch self {
        case .sharpen, .grain, .vignette: return false
        default: return true
        }
    }

    func displayString(for value: Double) -> String {
        switch self {
        case .exposure:
            return String(format: "%+.2f", value)
        default:
            let scaled = Int((value * 100).rounded())
            return isCentered ? String(format: "%+d", scaled) : "\(scaled)"
        }
    }
}

struct BasicAdjustments: Equatable {
    var exposure: Double = 0.0     // -2.0 ... 2.0 EV
    var contrast: Double = 0.0     // -1.0 ... 1.0
    var saturation: Double = 0.0   // -1.0 ... 1.0
    var highlights: Double = 0.0   // -1.0 ... 1.0
    var shadows: Double = 0.0      // -1.0 ... 1.0
    var temperature: Double = 0.0  // -1.0 ... 1.0
    var tint: Double = 0.0         // -1.0 ... 1.0
    var sharpen: Double = 0.0      //  0.0 ... 1.0
    var grain: Double = 0.0        //  0.0 ... 1.0
    var vignette: Double = 0.0     //  0.0 ... 1.0

    var isDefault: Bool {
        self == BasicAdjustments()
    }

    subscript(param: AdjustmentParameter) -> Double {
        get {
            switch param {
            case .exposure: return exposure
            case .contrast: return contrast
            case .saturation: return saturation
            case .highlights: return highlights
            case .shadows: return shadows
            case .temperature: return temperature
            case .tint: return tint
            case .sharpen: return sharpen
            case .grain: return grain
            case .vignette: return vignette
            }
        }
        set {
            switch param {
            case .exposure: exposure = newValue
            case .contrast: contrast = newValue
            case .saturation: saturation = newValue
            case .highlights: highlights = newValue
            case .shadows: shadows = newValue
            case .temperature: temperature = newValue
            case .tint: tint = newValue
            case .sharpen: sharpen = newValue
            case .grain: grain = newValue
            case .vignette: vignette = newValue
            }
        }
    }
}

// MARK: - Quick Enhance Actions

enum QuickActionType: String, CaseIterable, Identifiable {
    case autoExposure
    case autoWhiteBalance
    case autoDehaze
    case lightBeauty

    var id: String { rawValue }

    var title: String {
        switch self {
        case .autoExposure: return "自动曝光"
        case .autoWhiteBalance: return "白平衡"
        case .autoDehaze: return "去雾"
        case .lightBeauty: return "轻度美颜"
        }
    }

    var iconName: String {
        switch self {
        case .autoExposure: return "sun.max.trianglebadge.exclamationmark"
        case .autoWhiteBalance: return "dial.medium"
        case .autoDehaze: return "aqi.low"
        case .lightBeauty: return "wand.and.stars"
        }
    }
}

// MARK: - Portrait Beauty

enum BeautyParameter: String, CaseIterable, Identifiable {
    case smoothing
    case whitening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smoothing: return "磨皮"
        case .whitening: return "美白"
        }
    }

    var iconName: String {
        switch self {
        case .smoothing: return "face.smiling"
        case .whitening: return "sparkle"
        }
    }
}

struct BeautySettings: Equatable {
    var smoothing: Double = 0.0  // 0.0 ... 1.0
    var whitening: Double = 0.0  // 0.0 ... 1.0

    var isDefault: Bool {
        smoothing < 0.001 && whitening < 0.001
    }
}

// MARK: - Portrait Slim / Face Reshape / Body Shape

struct ReshapeSettings: Equatable {
    // 自动模式：瘦脸瘦身 (0.0 ... 1.0, 轻柔自然)
    var faceSlim: Double = 0.0
    var legSlim: Double = 0.0
    var waistSlim: Double = 0.0
    var armSlim: Double = 0.0

    // 面部重塑基础版 (-1.0 ... 1.0)
    var faceWidth: Double = 0.0   // 负值收窄，正值加宽
    var chinLength: Double = 0.0  // 负值缩短，正值微拉长微收尖

    // 身材塑形基础版 (-1.0 ... 1.0)
    var waistShape: Double = 0.0  // 负值放松，正值收腰
    var legShape: Double = 0.0    // 负值放松，正值修饰纤细

    // 背景保护开关（启用时使用主体蒙版限制变形仅作用在人物内）
    var protectBackground: Bool = true

    var hasAnyWarp: Bool {
        faceSlim > 0.001 ||
        legSlim > 0.001 ||
        waistSlim > 0.001 ||
        armSlim > 0.001 ||
        abs(faceWidth) > 0.001 ||
        abs(chinLength) > 0.001 ||
        abs(waistShape) > 0.001 ||
        abs(legShape) > 0.001
    }

    var needsFaceDetection: Bool {
        faceSlim > 0.001 || abs(faceWidth) > 0.001 || abs(chinLength) > 0.001
    }

    var needsBodyDetection: Bool {
        legSlim > 0.001 || waistSlim > 0.001 || armSlim > 0.001 || abs(waistShape) > 0.001 || abs(legShape) > 0.001
    }

    mutating func resetWarpValues() {
        faceSlim = 0
        legSlim = 0
        waistSlim = 0
        armSlim = 0
        faceWidth = 0
        chinLength = 0
        waistShape = 0
        legShape = 0
    }
}

// MARK: - Brush Strokes (局部去瑕 & 本地移除)

enum RetouchBrushMode: String, CaseIterable, Identifiable {
    case heal
    case protect

    var id: String { rawValue }

    var title: String {
        switch self {
        case .heal: return "去瑕笔"
        case .protect: return "保护笔"
        }
    }

    var iconName: String {
        switch self {
        case .heal: return "wand.and.rays"
        case .protect: return "shield.lefthalf.filled"
        }
    }
}

struct NormalizedBrushStroke: Equatable, Identifiable {
    let id: UUID
    /// Normalized points in `[0, 1]^2` relative to the orientation-normalized base image (top-left origin).
    var points: [CGPoint]
    /// Radius normalized relative to `min(imageWidth, imageHeight)`.
    var radius: CGFloat
    /// Used by retouch strokes (`true` = protect mask, `false` = heal/remove mask).
    var isProtect: Bool

    init(id: UUID = UUID(), points: [CGPoint], radius: CGFloat, isProtect: Bool = false) {
        self.id = id
        self.points = points
        self.radius = radius
        self.isProtect = isProtect
    }
}

// MARK: - Lens Blur (镜头模糊)

struct LensBlurSettings: Equatable {
    var intensity: Double = 0.0   // 0.0 ... 1.0
    var bokehBoost: Double = 0.25 // 0.0 ... 1.0

    var isDefault: Bool {
        intensity < 0.001
    }
}

// MARK: - Subject / Background Mask Adjustments

enum MaskTarget: String, CaseIterable, Identifiable {
    case subject
    case background

    var id: String { rawValue }

    var title: String {
        switch self {
        case .subject: return "主体"
        case .background: return "背景"
        }
    }

    var iconName: String {
        switch self {
        case .subject: return "person.fill"
        case .background: return "photo.fill"
        }
    }
}

struct MaskAdjustments: Equatable {
    var subjectExposure: Double = 0.0      // -2.0 ... 2.0 EV
    var subjectSaturation: Double = 0.0    // -1.0 ... 1.0
    var backgroundExposure: Double = 0.0   // -2.0 ... 2.0 EV
    var backgroundSaturation: Double = 0.0 // -1.0 ... 1.0
    var invertMask: Bool = false

    var hasAdjustments: Bool {
        abs(subjectExposure) > 0.001 ||
        abs(subjectSaturation) > 0.001 ||
        abs(backgroundExposure) > 0.001 ||
        abs(backgroundSaturation) > 0.001
    }

    var isDefault: Bool {
        !hasAdjustments && !invertMask
    }
}

// MARK: - Crop & Geometry

enum CropAspectRatio: String, CaseIterable, Identifiable {
    case free
    case ratio1x1
    case ratio3x4
    case ratio9x16
    case ratio16x9

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: return "自由"
        case .ratio1x1: return "1:1"
        case .ratio3x4: return "3:4"
        case .ratio9x16: return "9:16"
        case .ratio16x9: return "16:9"
        }
    }

    /// Width / height ratio in display space, or nil for freeform.
    var value: CGFloat? {
        switch self {
        case .free: return nil
        case .ratio1x1: return 1.0
        case .ratio3x4: return 3.0 / 4.0
        case .ratio9x16: return 9.0 / 16.0
        case .ratio16x9: return 16.0 / 9.0
        }
    }
}

struct CropGeometry: Equatable {
    /// Normalized crop rect in [0, 1] x [0, 1], origin at top-left (UIKit display coordinates)
    /// applied AFTER quarterTurns, flip, and straighten.
    var normalizedRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    var aspectRatio: CropAspectRatio = .free
    var quarterTurns: Int = 0       // 0, 1, 2, 3 clockwise 90° steps
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false
    var straightenDegrees: Double = 0.0 // -45 ... +45

    var isDefault: Bool {
        let full = CGRect(x: 0, y: 0, width: 1, height: 1)
        return abs(normalizedRect.origin.x - full.origin.x) < 0.001 &&
               abs(normalizedRect.origin.y - full.origin.y) < 0.001 &&
               abs(normalizedRect.size.width - full.size.width) < 0.001 &&
               abs(normalizedRect.size.height - full.size.height) < 0.001 &&
               quarterTurns == 0 &&
               !flipHorizontal &&
               !flipVertical &&
               abs(straightenDegrees) < 0.01
    }

    var hasTransformOnly: Bool {
        quarterTurns != 0 || flipHorizontal || flipVertical || abs(straightenDegrees) >= 0.01
    }

    /// Returns a clamped normalized rect centered inside [0, 1]^2 matching target ratio for a given image size.
    static func fittedRect(for ratio: CropAspectRatio, imageSize: CGSize) -> CGRect {
        guard let targetRatio = ratio.value, imageSize.width > 0, imageSize.height > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let imageRatio = imageSize.width / imageSize.height
        if targetRatio > imageRatio {
            let h = min(1.0, imageRatio / targetRatio)
            return CGRect(x: 0, y: (1.0 - h) * 0.5, width: 1.0, height: h)
        } else {
            let w = min(1.0, targetRatio / imageRatio)
            return CGRect(x: (1.0 - w) * 0.5, y: 0, width: w, height: 1.0)
        }
    }
}

// MARK: - Complete Edit State

struct EditState: Equatable {
    var selectedFilterID: String = FilterPreset.originalID
    var filterIntensity: Double = 0.85
    var filterGlow: Double = 0.0          // 0.0 ... 1.0 (滤镜发光)
    var filterExposure: Double = 0.0      // -1.5 ... 1.5 EV (滤镜曝光)
    var adjustments: BasicAdjustments = BasicAdjustments()
    var beauty: BeautySettings = BeautySettings()
    var reshape: ReshapeSettings = ReshapeSettings()
    var retouchStrokes: [NormalizedBrushStroke] = []
    var removalStrokes: [NormalizedBrushStroke] = []
    var lensBlur: LensBlurSettings = LensBlurSettings()
    var mask: MaskAdjustments = MaskAdjustments()
    var crop: CropGeometry = CropGeometry()

    var hasAnyEdits: Bool {
        selectedFilterID != FilterPreset.originalID ||
        filterGlow > 0.001 ||
        abs(filterExposure) > 0.001 ||
        !adjustments.isDefault ||
        !beauty.isDefault ||
        reshape.hasAnyWarp ||
        !retouchStrokes.isEmpty ||
        !removalStrokes.isEmpty ||
        !lensBlur.isDefault ||
        mask.hasAdjustments ||
        !crop.isDefault
    }

    var selectedPreset: FilterPreset {
        FilterPreset.preset(withID: selectedFilterID)
    }
}

// MARK: - Export Options

enum ExportFormat: String, CaseIterable, Identifiable {
    case jpeg
    case png

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        }
    }
}

struct ExportOptions: Equatable {
    var preserveOriginalSize: Bool = true
    var maxDimensionWhenScaled: CGFloat = 2048
    var format: ExportFormat = .jpeg
    var jpegQuality: Double = 0.94
}
