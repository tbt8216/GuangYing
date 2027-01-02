import Foundation

// MARK: - Filter Categories

enum FilterCategory: String, CaseIterable, Identifiable {
    case favorites
    case film
    case landscape
    case portrait
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .favorites: return "收藏"
        case .film: return "胶片"
        case .landscape: return "风景"
        case .portrait: return "人像"
        case .night: return "夜景"
        }
    }
}

// MARK: - Filter Color Grading Recipe

struct RGBColor: Equatable {
    let r: Float
    let g: Float
    let b: Float

    static let zero = RGBColor(r: 0, g: 0, b: 0)
}

/// Parametric color-grading recipe compiled into a fast 3D Color Cube + subtle finish effects.
struct FilterRecipe: Equatable {
    // Exposure in stops (-1.0 ... 1.0)
    var exposure: Float = 0.0
    // Contrast around midtone (-0.5 ... 0.8)
    var contrast: Float = 0.0
    // Black lift (matte fade, 0.0 ... 0.22)
    var blackLift: Float = 0.0
    // White ceiling pull-down (0.0 ... 0.16)
    var whiteDrop: Float = 0.0
    // Midtone gamma bias (-0.3 ... 0.3, positive brightens)
    var midtoneLift: Float = 0.0
    // S-curve filmic toe/shoulder strength (0.0 ... 0.6)
    var filmCurve: Float = 0.0
    // Global saturation multiplier (0.0 ... 1.7)
    var saturation: Float = 1.0
    // Vibrance-like boost focused on less saturated pixels (-0.5 ... 0.7)
    var vibrance: Float = 0.0
    // Temperature shift (-0.35 cool blue ... +0.35 warm amber)
    var warmth: Float = 0.0
    // Tint shift (-0.25 green ... +0.25 magenta)
    var tint: Float = 0.0
    // Split toning for shadows and highlights
    var shadowTint: RGBColor = .zero
    var midtoneTint: RGBColor = .zero
    var highlightTint: RGBColor = .zero
    // Per-channel gain multipliers
    var channelGain: RGBColor = RGBColor(r: 1, g: 1, b: 1)
    // Monochrome mix (0 = color, 1 = full B&W)
    var monochrome: Float = 0.0
    // Subtle finishing effects applied after the 3D LUT
    var grain: Float = 0.0
    var vignette: Float = 0.0
    var sharpen: Float = 0.0
    // Subtle warm/airy glow (0 ... 0.3)
    var glow: Float = 0.0
}

// MARK: - Filter Preset Definition (36 presets across 4 groups)

struct FilterPreset: Identifiable, Equatable {
    static let originalID = "original"

    let id: String
    let name: String
    let category: FilterCategory?
    let badgeHex: UInt32
    let recipe: FilterRecipe

    var isOriginal: Bool { id == Self.originalID }

    static let original = FilterPreset(
        id: originalID,
        name: "原图",
        category: nil,
        badgeHex: 0x8E8E93,
        recipe: FilterRecipe()
    )

    static let allPresets: [FilterPreset] = filmPresets + landscapePresets + portraitPresets + nightPresets

    static func presets(in category: FilterCategory) -> [FilterPreset] {
        allPresets.filter { $0.category == category }
    }

    static func preset(withID id: String) -> FilterPreset {
        if id == originalID { return .original }
        return allPresets.first(where: { $0.id == id }) ?? .original
    }

    // MARK: 1. 胶片 (9 filters)
    static let filmPresets: [FilterPreset] = [
        FilterPreset(
            id: "film_guatape",
            name: "瓜塔佩胶片",
            category: .film,
            badgeHex: 0xE6A14B,
            recipe: FilterRecipe(
                exposure: 0.08,
                contrast: 0.14,
                blackLift: 0.055,
                whiteDrop: 0.03,
                midtoneLift: 0.04,
                filmCurve: 0.25,
                saturation: 1.14,
                vibrance: 0.22,
                warmth: 0.11,
                tint: -0.02,
                shadowTint: RGBColor(r: -0.06, g: 0.03, b: 0.07),
                midtoneTint: RGBColor(r: 0.03, g: 0.01, b: -0.02),
                highlightTint: RGBColor(r: 0.08, g: 0.03, b: -0.05),
                channelGain: RGBColor(r: 1.04, g: 1.01, b: 0.96),
                grain: 0.18,
                vignette: 0.16
            )
        ),
        FilterPreset(
            id: "film_warm_skin",
            name: "暖肤胶片",
            category: .film,
            badgeHex: 0xE8B490,
            recipe: FilterRecipe(
                exposure: 0.10,
                contrast: 0.05,
                blackLift: 0.065,
                whiteDrop: 0.04,
                midtoneLift: 0.06,
                filmCurve: 0.18,
                saturation: 0.98,
                vibrance: 0.14,
                warmth: 0.13,
                tint: 0.04,
                shadowTint: RGBColor(r: 0.03, g: 0.01, b: -0.02),
                highlightTint: RGBColor(r: 0.07, g: 0.02, b: -0.03),
                channelGain: RGBColor(r: 1.05, g: 1.01, b: 0.95),
                grain: 0.14,
                glow: 0.08
            )
        ),
        FilterPreset(
            id: "film_bw",
            name: "黑白胶片",
            category: .film,
            badgeHex: 0x99999F,
            recipe: FilterRecipe(
                exposure: 0.02,
                contrast: 0.28,
                blackLift: 0.04,
                whiteDrop: 0.02,
                filmCurve: 0.35,
                saturation: 0.0,
                monochrome: 1.0,
                grain: 0.26,
                vignette: 0.24
            )
        ),
        FilterPreset(
            id: "film_vintage_fade",
            name: "复古褪色",
            category: .film,
            badgeHex: 0xC8A986,
            recipe: FilterRecipe(
                exposure: 0.04,
                contrast: -0.10,
                blackLift: 0.13,
                whiteDrop: 0.08,
                midtoneLift: 0.03,
                filmCurve: 0.12,
                saturation: 0.80,
                warmth: 0.09,
                tint: 0.02,
                shadowTint: RGBColor(r: 0.02, g: 0.04, b: 0.03),
                highlightTint: RGBColor(r: 0.08, g: 0.04, b: -0.04),
                grain: 0.24,
                vignette: 0.20
            )
        ),
        FilterPreset(
            id: "film_fuji_teal",
            name: "富士青绿",
            category: .film,
            badgeHex: 0x4EA39A,
            recipe: FilterRecipe(
                exposure: 0.06,
                contrast: 0.12,
                blackLift: 0.045,
                whiteDrop: 0.02,
                filmCurve: 0.22,
                saturation: 1.05,
                vibrance: 0.16,
                warmth: -0.06,
                tint: -0.06,
                shadowTint: RGBColor(r: -0.07, g: 0.05, b: 0.06),
                highlightTint: RGBColor(r: 0.04, g: 0.02, b: -0.03),
                channelGain: RGBColor(r: 0.96, g: 1.04, b: 1.02),
                grain: 0.16
            )
        ),
        FilterPreset(
            id: "film_kodak_gold",
            name: "柯达金黄",
            category: .film,
            badgeHex: 0xF0C045,
            recipe: FilterRecipe(
                exposure: 0.07,
                contrast: 0.18,
                blackLift: 0.04,
                whiteDrop: 0.02,
                filmCurve: 0.24,
                saturation: 1.18,
                vibrance: 0.20,
                warmth: 0.16,
                tint: 0.01,
                shadowTint: RGBColor(r: 0.04, g: 0.01, b: -0.05),
                highlightTint: RGBColor(r: 0.10, g: 0.06, b: -0.06),
                channelGain: RGBColor(r: 1.07, g: 1.03, b: 0.90),
                grain: 0.20,
                vignette: 0.12
            )
        ),
        FilterPreset(
            id: "film_jp_airy",
            name: "日系空气",
            category: .film,
            badgeHex: 0x9FD0DA,
            recipe: FilterRecipe(
                exposure: 0.20,
                contrast: -0.08,
                blackLift: 0.09,
                whiteDrop: 0.05,
                midtoneLift: 0.10,
                saturation: 0.88,
                vibrance: 0.10,
                warmth: -0.08,
                tint: -0.03,
                shadowTint: RGBColor(r: -0.04, g: 0.02, b: 0.06),
                highlightTint: RGBColor(r: -0.01, g: 0.02, b: 0.03),
                grain: 0.08
            )
        ),
        FilterPreset(
            id: "film_polaroid",
            name: "拍立得",
            category: .film,
            badgeHex: 0xD8B4A6,
            recipe: FilterRecipe(
                exposure: 0.08,
                contrast: -0.04,
                blackLift: 0.12,
                whiteDrop: 0.07,
                midtoneLift: 0.05,
                saturation: 0.92,
                warmth: 0.05,
                tint: 0.05,
                shadowTint: RGBColor(r: -0.02, g: 0.05, b: 0.03),
                highlightTint: RGBColor(r: 0.08, g: 0.03, b: 0.02),
                grain: 0.15,
                vignette: 0.18,
                glow: 0.12
            )
        ),
        FilterPreset(
            id: "film_teal_orange",
            name: "电影青橙",
            category: .film,
            badgeHex: 0x3D9AA8,
            recipe: FilterRecipe(
                exposure: 0.0,
                contrast: 0.22,
                blackLift: 0.03,
                whiteDrop: 0.02,
                filmCurve: 0.30,
                saturation: 1.12,
                vibrance: 0.18,
                warmth: 0.03,
                shadowTint: RGBColor(r: -0.09, g: 0.02, b: 0.10),
                highlightTint: RGBColor(r: 0.12, g: 0.04, b: -0.08),
                grain: 0.16,
                vignette: 0.25
            )
        )
    ]

    // MARK: 2. 风景 (9 filters)
    static let landscapePresets: [FilterPreset] = [
        FilterPreset(
            id: "land_alpine",
            name: "雪山通透",
            category: .landscape,
            badgeHex: 0x8FC6EA,
            recipe: FilterRecipe(
                exposure: 0.12,
                contrast: 0.20,
                midtoneLift: 0.05,
                filmCurve: 0.20,
                saturation: 1.08,
                vibrance: 0.26,
                warmth: -0.10,
                tint: -0.01,
                shadowTint: RGBColor(r: -0.05, g: 0.0, b: 0.08),
                highlightTint: RGBColor(r: 0.0, g: 0.02, b: 0.05),
                sharpen: 0.32
            )
        ),
        FilterPreset(
            id: "land_blue_sky",
            name: "蓝天",
            category: .landscape,
            badgeHex: 0x4A98E8,
            recipe: FilterRecipe(
                exposure: 0.05,
                contrast: 0.16,
                filmCurve: 0.16,
                saturation: 1.22,
                vibrance: 0.32,
                warmth: -0.08,
                shadowTint: RGBColor(r: -0.04, g: 0.01, b: 0.06),
                channelGain: RGBColor(r: 0.96, g: 1.01, b: 1.09),
                sharpen: 0.22
            )
        ),
        FilterPreset(
            id: "land_forest",
            name: "森系",
            category: .landscape,
            badgeHex: 0x3F8A5B,
            recipe: FilterRecipe(
                exposure: -0.06,
                contrast: 0.16,
                blackLift: 0.05,
                whiteDrop: 0.05,
                filmCurve: 0.26,
                saturation: 0.96,
                vibrance: 0.18,
                warmth: -0.02,
                tint: -0.09,
                shadowTint: RGBColor(r: -0.05, g: 0.06, b: 0.02),
                highlightTint: RGBColor(r: 0.04, g: 0.05, b: -0.02),
                channelGain: RGBColor(r: 0.95, g: 1.05, b: 0.94),
                vignette: 0.22
            )
        ),
        FilterPreset(
            id: "land_sunset",
            name: "晚霞",
            category: .landscape,
            badgeHex: 0xF07B4F,
            recipe: FilterRecipe(
                exposure: 0.04,
                contrast: 0.18,
                blackLift: 0.02,
                filmCurve: 0.24,
                saturation: 1.24,
                vibrance: 0.25,
                warmth: 0.22,
                tint: 0.10,
                shadowTint: RGBColor(r: 0.05, g: -0.02, b: 0.06),
                highlightTint: RGBColor(r: 0.13, g: 0.04, b: -0.07),
                channelGain: RGBColor(r: 1.08, g: 1.0, b: 0.91),
                vignette: 0.14
            )
        ),
        FilterPreset(
            id: "land_coast",
            name: "蔚蓝海岸",
            category: .landscape,
            badgeHex: 0x3CBAC8,
            recipe: FilterRecipe(
                exposure: 0.10,
                contrast: 0.12,
                blackLift: 0.03,
                midtoneLift: 0.06,
                saturation: 1.15,
                vibrance: 0.28,
                warmth: -0.05,
                tint: -0.05,
                shadowTint: RGBColor(r: -0.06, g: 0.04, b: 0.08),
                highlightTint: RGBColor(r: 0.05, g: 0.03, b: -0.01),
                sharpen: 0.18
            )
        ),
        FilterPreset(
            id: "land_autumn",
            name: "秋日枫叶",
            category: .landscape,
            badgeHex: 0xCF6338,
            recipe: FilterRecipe(
                exposure: 0.02,
                contrast: 0.18,
                blackLift: 0.03,
                filmCurve: 0.25,
                saturation: 1.18,
                vibrance: 0.22,
                warmth: 0.19,
                tint: 0.04,
                shadowTint: RGBColor(r: 0.04, g: 0.0, b: -0.05),
                highlightTint: RGBColor(r: 0.10, g: 0.03, b: -0.07),
                channelGain: RGBColor(r: 1.08, g: 0.99, b: 0.89),
                vignette: 0.15
            )
        ),
        FilterPreset(
            id: "land_plateau",
            name: "高原日光",
            category: .landscape,
            badgeHex: 0xD9A959,
            recipe: FilterRecipe(
                exposure: 0.04,
                contrast: 0.26,
                filmCurve: 0.30,
                saturation: 1.16,
                vibrance: 0.24,
                warmth: 0.07,
                shadowTint: RGBColor(r: -0.04, g: 0.0, b: 0.07),
                highlightTint: RGBColor(r: 0.07, g: 0.04, b: -0.03),
                sharpen: 0.35
            )
        ),
        FilterPreset(
            id: "land_mist",
            name: "云雾冷灰",
            category: .landscape,
            badgeHex: 0x8F9AA6,
            recipe: FilterRecipe(
                exposure: 0.08,
                contrast: -0.06,
                blackLift: 0.11,
                whiteDrop: 0.06,
                saturation: 0.68,
                warmth: -0.10,
                tint: -0.01,
                shadowTint: RGBColor(r: -0.04, g: 0.0, b: 0.05),
                highlightTint: RGBColor(r: -0.01, g: 0.01, b: 0.04),
                sharpen: 0.12
            )
        ),
        FilterPreset(
            id: "land_emerald",
            name: "翡翠山谷",
            category: .landscape,
            badgeHex: 0x2F9F7A,
            recipe: FilterRecipe(
                exposure: 0.06,
                contrast: 0.16,
                filmCurve: 0.20,
                saturation: 1.18,
                vibrance: 0.28,
                warmth: 0.02,
                tint: -0.08,
                shadowTint: RGBColor(r: -0.06, g: 0.06, b: 0.04),
                highlightTint: RGBColor(r: 0.06, g: 0.05, b: -0.03),
                sharpen: 0.24
            )
        )
    ]

    // MARK: 3. 人像 (9 filters)
    static let portraitPresets: [FilterPreset] = [
        FilterPreset(
            id: "port_cream",
            name: "奶油肌",
            category: .portrait,
            badgeHex: 0xF5D4BF,
            recipe: FilterRecipe(
                exposure: 0.18,
                contrast: -0.06,
                blackLift: 0.075,
                whiteDrop: 0.04,
                midtoneLift: 0.12,
                saturation: 0.94,
                vibrance: 0.12,
                warmth: 0.07,
                tint: 0.04,
                shadowTint: RGBColor(r: 0.03, g: 0.01, b: 0.0),
                highlightTint: RGBColor(r: 0.05, g: 0.02, b: -0.02),
                glow: 0.14
            )
        ),
        FilterPreset(
            id: "port_clear",
            name: "清透",
            category: .portrait,
            badgeHex: 0xC9E3EE,
            recipe: FilterRecipe(
                exposure: 0.14,
                contrast: 0.06,
                blackLift: 0.04,
                midtoneLift: 0.08,
                saturation: 1.02,
                vibrance: 0.16,
                warmth: -0.05,
                tint: 0.01,
                shadowTint: RGBColor(r: -0.02, g: 0.01, b: 0.04),
                highlightTint: RGBColor(r: 0.02, g: 0.02, b: 0.03),
                sharpen: 0.15
            )
        ),
        FilterPreset(
            id: "port_hk",
            name: "港风",
            category: .portrait,
            badgeHex: 0xC75B4B,
            recipe: FilterRecipe(
                exposure: -0.02,
                contrast: 0.22,
                blackLift: 0.05,
                whiteDrop: 0.04,
                filmCurve: 0.30,
                saturation: 1.08,
                warmth: 0.10,
                tint: -0.04,
                shadowTint: RGBColor(r: -0.04, g: 0.05, b: 0.02),
                midtoneTint: RGBColor(r: 0.05, g: 0.01, b: -0.03),
                highlightTint: RGBColor(r: 0.09, g: 0.02, b: -0.04),
                channelGain: RGBColor(r: 1.07, g: 1.0, b: 0.92),
                grain: 0.22,
                vignette: 0.24
            )
        ),
        FilterPreset(
            id: "port_ivory",
            name: "冷白皮",
            category: .portrait,
            badgeHex: 0xE6EAF2,
            recipe: FilterRecipe(
                exposure: 0.22,
                contrast: 0.02,
                blackLift: 0.05,
                midtoneLift: 0.14,
                saturation: 0.90,
                warmth: -0.11,
                tint: 0.03,
                highlightTint: RGBColor(r: 0.01, g: 0.01, b: 0.05),
                glow: 0.08
            )
        ),
        FilterPreset(
            id: "port_peach",
            name: "蜜桃粉",
            category: .portrait,
            badgeHex: 0xF2A6B3,
            recipe: FilterRecipe(
                exposure: 0.15,
                contrast: -0.02,
                blackLift: 0.06,
                midtoneLift: 0.09,
                saturation: 1.04,
                vibrance: 0.15,
                warmth: 0.06,
                tint: 0.11,
                shadowTint: RGBColor(r: 0.03, g: 0.0, b: 0.03),
                highlightTint: RGBColor(r: 0.07, g: 0.02, b: 0.02),
                glow: 0.10
            )
        ),
        FilterPreset(
            id: "port_french",
            name: "法式复古",
            category: .portrait,
            badgeHex: 0xB89A7E,
            recipe: FilterRecipe(
                exposure: 0.05,
                contrast: 0.08,
                blackLift: 0.10,
                whiteDrop: 0.06,
                filmCurve: 0.20,
                saturation: 0.84,
                warmth: 0.12,
                tint: 0.02,
                shadowTint: RGBColor(r: 0.04, g: 0.02, b: -0.02),
                highlightTint: RGBColor(r: 0.08, g: 0.04, b: -0.04),
                grain: 0.18,
                vignette: 0.18
            )
        ),
        FilterPreset(
            id: "port_soft",
            name: "柔光胶片",
            category: .portrait,
            badgeHex: 0xDFC4B2,
            recipe: FilterRecipe(
                exposure: 0.12,
                contrast: -0.05,
                blackLift: 0.08,
                whiteDrop: 0.05,
                midtoneLift: 0.08,
                saturation: 0.93,
                warmth: 0.08,
                tint: 0.03,
                grain: 0.12,
                glow: 0.18
            )
        ),
        FilterPreset(
            id: "port_fresh",
            name: "元气少女",
            category: .portrait,
            badgeHex: 0xF7B884,
            recipe: FilterRecipe(
                exposure: 0.14,
                contrast: 0.10,
                blackLift: 0.03,
                midtoneLift: 0.09,
                saturation: 1.12,
                vibrance: 0.20,
                warmth: 0.08,
                tint: 0.05,
                highlightTint: RGBColor(r: 0.06, g: 0.03, b: -0.02),
                sharpen: 0.10
            )
        ),
        FilterPreset(
            id: "port_editorial",
            name: "高级灰",
            category: .portrait,
            badgeHex: 0x7E7F87,
            recipe: FilterRecipe(
                exposure: 0.02,
                contrast: 0.16,
                blackLift: 0.065,
                whiteDrop: 0.04,
                filmCurve: 0.26,
                saturation: 0.65,
                warmth: -0.03,
                shadowTint: RGBColor(r: -0.01, g: 0.0, b: 0.03),
                highlightTint: RGBColor(r: 0.02, g: 0.02, b: 0.01),
                vignette: 0.14,
                sharpen: 0.18
            )
        )
    ]

    // MARK: 4. 夜景 (9 filters)
    static let nightPresets: [FilterPreset] = [
        FilterPreset(
            id: "night_neon",
            name: "霓虹街头",
            category: .night,
            badgeHex: 0xD94DA8,
            recipe: FilterRecipe(
                exposure: 0.04,
                contrast: 0.26,
                blackLift: 0.02,
                filmCurve: 0.30,
                saturation: 1.24,
                vibrance: 0.28,
                tint: 0.12,
                shadowTint: RGBColor(r: -0.08, g: 0.02, b: 0.11),
                highlightTint: RGBColor(r: 0.12, g: -0.02, b: 0.09),
                grain: 0.18,
                vignette: 0.26
            )
        ),
        FilterPreset(
            id: "night_cyber",
            name: "赛博",
            category: .night,
            badgeHex: 0x2CE0E8,
            recipe: FilterRecipe(
                exposure: 0.05,
                contrast: 0.30,
                blackLift: 0.02,
                filmCurve: 0.34,
                saturation: 1.28,
                vibrance: 0.30,
                warmth: -0.14,
                tint: 0.14,
                shadowTint: RGBColor(r: 0.06, g: -0.04, b: 0.13),
                highlightTint: RGBColor(r: -0.08, g: 0.10, b: 0.12),
                vignette: 0.28,
                sharpen: 0.22
            )
        ),
        FilterPreset(
            id: "night_midnight",
            name: "夜色",
            category: .night,
            badgeHex: 0x3A5894,
            recipe: FilterRecipe(
                exposure: -0.05,
                contrast: 0.18,
                blackLift: 0.03,
                midtoneLift: 0.06,
                filmCurve: 0.24,
                saturation: 0.96,
                vibrance: 0.15,
                warmth: -0.16,
                shadowTint: RGBColor(r: -0.06, g: -0.01, b: 0.10),
                highlightTint: RGBColor(r: 0.0, g: 0.03, b: 0.08),
                vignette: 0.28
            )
        ),
        FilterPreset(
            id: "night_warm_alley",
            name: "暖灯巷口",
            category: .night,
            badgeHex: 0xE6953E,
            recipe: FilterRecipe(
                exposure: 0.06,
                contrast: 0.20,
                blackLift: 0.04,
                midtoneLift: 0.05,
                filmCurve: 0.26,
                saturation: 1.12,
                warmth: 0.20,
                shadowTint: RGBColor(r: -0.02, g: 0.01, b: 0.04),
                highlightTint: RGBColor(r: 0.13, g: 0.06, b: -0.07),
                grain: 0.22,
                vignette: 0.30
            )
        ),
        FilterPreset(
            id: "night_blue_hour",
            name: "蓝调时刻",
            category: .night,
            badgeHex: 0x3E73C2,
            recipe: FilterRecipe(
                exposure: 0.04,
                contrast: 0.16,
                midtoneLift: 0.07,
                filmCurve: 0.22,
                saturation: 1.14,
                vibrance: 0.24,
                warmth: -0.20,
                tint: 0.04,
                shadowTint: RGBColor(r: -0.07, g: 0.01, b: 0.12),
                highlightTint: RGBColor(r: 0.05, g: 0.02, b: 0.06),
                sharpen: 0.18
            )
        ),
        FilterPreset(
            id: "night_rain",
            name: "雨夜反光",
            category: .night,
            badgeHex: 0x458A99,
            recipe: FilterRecipe(
                exposure: 0.0,
                contrast: 0.26,
                blackLift: 0.02,
                filmCurve: 0.30,
                saturation: 1.06,
                vibrance: 0.20,
                warmth: -0.10,
                tint: -0.04,
                shadowTint: RGBColor(r: -0.07, g: 0.04, b: 0.07),
                highlightTint: RGBColor(r: 0.02, g: 0.05, b: 0.06),
                vignette: 0.26,
                sharpen: 0.32
            )
        ),
        FilterPreset(
            id: "night_tokyo",
            name: "东京暗夜",
            category: .night,
            badgeHex: 0x526D82,
            recipe: FilterRecipe(
                exposure: -0.04,
                contrast: 0.22,
                blackLift: 0.055,
                whiteDrop: 0.03,
                filmCurve: 0.28,
                saturation: 0.90,
                vibrance: 0.18,
                warmth: -0.08,
                tint: -0.03,
                shadowTint: RGBColor(r: -0.06, g: 0.03, b: 0.07),
                highlightTint: RGBColor(r: 0.08, g: 0.04, b: 0.01),
                grain: 0.20,
                vignette: 0.24
            )
        ),
        FilterPreset(
            id: "night_club",
            name: "复古夜店",
            category: .night,
            badgeHex: 0xC4497B,
            recipe: FilterRecipe(
                exposure: 0.05,
                contrast: 0.24,
                blackLift: 0.05,
                filmCurve: 0.26,
                saturation: 1.18,
                warmth: 0.08,
                tint: 0.16,
                shadowTint: RGBColor(r: 0.06, g: -0.03, b: 0.06),
                highlightTint: RGBColor(r: 0.11, g: 0.01, b: 0.05),
                grain: 0.25,
                vignette: 0.34,
                glow: 0.14
            )
        ),
        FilterPreset(
            id: "night_noir",
            name: "黑白夜影",
            category: .night,
            badgeHex: 0x5A5A60,
            recipe: FilterRecipe(
                exposure: -0.02,
                contrast: 0.38,
                blackLift: 0.02,
                filmCurve: 0.42,
                saturation: 0.0,
                monochrome: 1.0,
                grain: 0.28,
                vignette: 0.38,
                sharpen: 0.18
            )
        )
    ]
}
