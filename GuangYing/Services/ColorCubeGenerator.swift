import Foundation

/// Generates and caches 3D Color LUT data for `CIColorCubeWithColorSpace`.
final class ColorCubeGenerator {
    static let shared = ColorCubeGenerator()

    let filterCubeDimension = 24
    let skinMaskCubeDimension = 24

    private var filterCubeCache: [String: Data] = [:]
    private var skinMaskCubeData: Data?
    private let lock = NSLock()

    private init() {}

    /// Returns cached 3D LUT RGBA Float32 cube data for a given filter preset.
    func cubeData(for preset: FilterPreset) -> Data {
        lock.lock()
        if let cached = filterCubeCache[preset.id] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let data = buildFilterCube(recipe: preset.recipe, dimension: filterCubeDimension)

        lock.lock()
        filterCubeCache[preset.id] = data
        lock.unlock()
        return data
    }

    /// Returns cached 3D LUT that outputs a soft grayscale skin-tone probability mask in RGB.
    func skinMaskCube() -> Data {
        lock.lock()
        if let cached = skinMaskCubeData {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let data = buildSkinMaskCube(dimension: skinMaskCubeDimension)

        lock.lock()
        skinMaskCubeData = data
        lock.unlock()
        return data
    }

    func clearCache() {
        lock.lock()
        filterCubeCache.removeAll()
        lock.unlock()
    }

    // MARK: - Filter Cube Builder

    private func buildFilterCube(recipe: FilterRecipe, dimension: Int) -> Data {
        let count = dimension * dimension * dimension * 4
        var buffer = [Float](repeating: 0, count: count)
        let denom = Float(dimension - 1)
        let exposureGain = powf(2.0, recipe.exposure)

        var offset = 0
        for bIndex in 0..<dimension {
            let b0 = Float(bIndex) / denom
            for gIndex in 0..<dimension {
                let g0 = Float(gIndex) / denom
                for rIndex in 0..<dimension {
                    let r0 = Float(rIndex) / denom

                    // 1. Exposure gain
                    var r = r0 * exposureGain
                    var g = g0 * exposureGain
                    var b = b0 * exposureGain

                    // 2. Per-channel gain & white balance (warmth / tint)
                    r *= recipe.channelGain.r * (1.0 + recipe.warmth * 0.45 + recipe.tint * 0.22)
                    g *= recipe.channelGain.g * (1.0 - recipe.tint * 0.26)
                    b *= recipe.channelGain.b * (1.0 - recipe.warmth * 0.48 + recipe.tint * 0.18)

                    r = clamp01(r)
                    g = clamp01(g)
                    b = clamp01(b)

                    // 3. Midtone lift (gentle gamma curve)
                    if abs(recipe.midtoneLift) > 0.0001 {
                        let gamma = max(0.55, 1.0 - recipe.midtoneLift * 0.85)
                        r = powf(r, gamma)
                        g = powf(g, gamma)
                        b = powf(b, gamma)
                    }

                    // 4. Contrast around 0.5 mid-gray
                    if abs(recipe.contrast) > 0.0001 {
                        let factor = 1.0 + recipe.contrast * 0.9
                        r = clamp01((r - 0.5) * factor + 0.5)
                        g = clamp01((g - 0.5) * factor + 0.5)
                        b = clamp01((b - 0.5) * factor + 0.5)
                    }

                    // 5. Filmic S-curve (smoothstep blend)
                    if recipe.filmCurve > 0.0001 {
                        let k = min(1.0, recipe.filmCurve)
                        r = lerp(r, smoothstep(r), k)
                        g = lerp(g, smoothstep(g), k)
                        b = lerp(b, smoothstep(b), k)
                    }

                    // 6. Split toning based on pixel luminance
                    let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    let shadowWeight = powf(1.0 - lum, 2.0)
                    let highlightWeight = powf(lum, 2.0)
                    let midtoneWeight = max(0.0, 1.0 - abs(lum - 0.5) * 2.0)

                    r += recipe.shadowTint.r * shadowWeight + recipe.midtoneTint.r * midtoneWeight + recipe.highlightTint.r * highlightWeight
                    g += recipe.shadowTint.g * shadowWeight + recipe.midtoneTint.g * midtoneWeight + recipe.highlightTint.g * highlightWeight
                    b += recipe.shadowTint.b * shadowWeight + recipe.midtoneTint.b * midtoneWeight + recipe.highlightTint.b * highlightWeight

                    r = clamp01(r)
                    g = clamp01(g)
                    b = clamp01(b)

                    // 7. Vibrance (boosts less saturated colors more, gently protects skin tones)
                    if abs(recipe.vibrance) > 0.0001 {
                        let maxC = max(r, max(g, b))
                        let minC = min(r, min(g, b))
                        let sat = maxC - minC
                        let boost = recipe.vibrance * (1.0 - sat) * 1.15
                        let avg = (r + g + b) / 3.0
                        r = clamp01(r + (r - avg) * boost)
                        g = clamp01(g + (g - avg) * boost)
                        b = clamp01(b + (b - avg) * boost)
                    }

                    // 8. Global saturation
                    let lumaSat = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    r = clamp01(lumaSat + (r - lumaSat) * recipe.saturation)
                    g = clamp01(lumaSat + (g - lumaSat) * recipe.saturation)
                    b = clamp01(lumaSat + (b - lumaSat) * recipe.saturation)

                    // 9. Monochrome mix (filmic channel weights for pleasant skin/sky separation)
                    if recipe.monochrome > 0.0001 {
                        let mono = clamp01(0.299 * r + 0.587 * g + 0.114 * b)
                        let m = min(1.0, recipe.monochrome)
                        r = lerp(r, mono, m)
                        g = lerp(g, mono, m)
                        b = lerp(b, mono, m)
                    }

                    // 10. Matte black lift & highlight roll-off
                    let range = max(0.2, 1.0 - recipe.blackLift - recipe.whiteDrop)
                    r = clamp01(recipe.blackLift + r * range)
                    g = clamp01(recipe.blackLift + g * range)
                    b = clamp01(recipe.blackLift + b * range)

                    buffer[offset] = r
                    buffer[offset + 1] = g
                    buffer[offset + 2] = b
                    buffer[offset + 3] = 1.0
                    offset += 4
                }
            }
        }

        return buffer.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: - Skin Mask Cube Builder (YCbCr chrominance detector)

    private func buildSkinMaskCube(dimension: Int) -> Data {
        let count = dimension * dimension * dimension * 4
        var buffer = [Float](repeating: 0, count: count)
        let denom = Float(dimension - 1)

        var offset = 0
        for bIndex in 0..<dimension {
            let b = Float(bIndex) / denom
            for gIndex in 0..<dimension {
                let g = Float(gIndex) / denom
                for rIndex in 0..<dimension {
                    let r = Float(rIndex) / denom

                    // Standard BT.601 YCbCr (normalized to 0...255 range)
                    let y = (0.299 * r + 0.587 * g + 0.114 * b) * 255.0
                    let cb = 128.0 - 0.168736 * r * 255.0 - 0.331264 * g * 255.0 + 0.5 * b * 255.0
                    let cr = 128.0 + 0.5 * r * 255.0 - 0.418688 * g * 255.0 - 0.081312 * b * 255.0

                    // Elliptical Gaussian skin probability centered around typical human skin chrominance
                    let dCb = (cb - 107.0) / 21.0
                    let dCr = (cr - 149.0) / 20.0
                    let distSq = dCb * dCb + dCr * dCr
                    let chromaProb = expf(-distSq * 0.9)

                    // Suppress near-black shadows where noise dominates and pure blown whites
                    let lowGate = smoothstepRange(edge0: 35.0, edge1: 85.0, x: y)
                    let highGate = 1.0 - smoothstepRange(edge0: 238.0, edge1: 254.0, x: y)

                    // Ensure red >= green >= blue-ish tendency softly to avoid yellow walls/green foliage
                    let warmGate = smoothstepRange(edge0: -0.02, edge1: 0.09, x: r - g)

                    let mask = clamp01(chromaProb * lowGate * highGate * (0.45 + 0.55 * warmGate))

                    buffer[offset] = mask
                    buffer[offset + 1] = mask
                    buffer[offset + 2] = mask
                    buffer[offset + 3] = 1.0
                    offset += 4
                }
            }
        }

        return buffer.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: - Math Helpers

    @inline(__always)
    private func clamp01(_ x: Float) -> Float {
        min(1.0, max(0.0, x))
    }

    @inline(__always)
    private func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + (b - a) * t
    }

    @inline(__always)
    private func smoothstep(_ x: Float) -> Float {
        let t = clamp01(x)
        return t * t * (3.0 - 2.0 * t)
    }

    @inline(__always)
    private func smoothstepRange(edge0: Float, edge1: Float, x: Float) -> Float {
        guard edge1 != edge0 else { return 0 }
        let t = clamp01((x - edge0) / (edge1 - edge0))
        return t * t * (3.0 - 2.0 * t)
    }
}
