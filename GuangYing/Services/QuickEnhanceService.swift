import CoreGraphics
import UIKit

/// 100% on-device photo analysis for Lightroom-style 快速操作 (自动曝光 / 白平衡 / 去雾 / 轻度美颜).
final class QuickEnhanceService {
    static let shared = QuickEnhanceService()

    private init() {}

    /// Analyzes luminance distribution to compute a gentle, balanced exposure + highlight/shadow adjustment.
    func computeAutoExposure(for image: UIImage) -> BasicAdjustments? {
        guard let samples = samplePixels(from: image) else { return nil }
        let lumas = samples.map { 0.2126 * $0.r + 0.7152 * $0.g + 0.0722 * $0.b }.sorted()
        guard !lumas.isEmpty else { return nil }

        let p05 = lumas[Int(Double(lumas.count - 1) * 0.05)]
        let p50 = lumas[Int(Double(lumas.count - 1) * 0.50)]
        let p95 = lumas[Int(Double(lumas.count - 1) * 0.95)]

        var adj = BasicAdjustments()

        // Target midtone around 0.48 with conservative EV step
        let targetMid = 0.48
        let evRaw = log2(max(0.08, targetMid) / max(0.08, p50))
        adj.exposure = clamp(evRaw * 0.42, min: -0.9, max: 1.0)

        // Recover highlights if bright end is hot
        if p95 > 0.86 {
            adj.highlights = clamp(-((p95 - 0.82) * 2.2), min: -0.55, max: 0.0)
        }
        // Gently open shadows if dark end is crushed
        if p05 < 0.14 {
            adj.shadows = clamp((0.18 - p05) * 2.4, min: 0.0, max: 0.52)
        }
        adj.contrast = 0.10
        return adj
    }

    /// Gray-World midtone white balance with gentle 60% damping so sunsets & golden hour keep natural warmth.
    func computeAutoWhiteBalance(for image: UIImage) -> (temperature: Double, tint: Double)? {
        guard let samples = samplePixels(from: image) else { return nil }
        let midtones = samples.filter { p in
            let luma = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
            return luma > 0.15 && luma < 0.88
        }
        let target = midtones.isEmpty ? samples : midtones
        guard !target.isEmpty else { return nil }

        var sumR = 0.0, sumG = 0.0, sumB = 0.0
        for p in target {
            sumR += p.r
            sumG += p.g
            sumB += p.b
        }
        let avgR = sumR / Double(target.count)
        let avgG = sumG / Double(target.count)
        let avgB = sumB / Double(target.count)
        let avgAll = (avgR + avgG + avgB) / 3.0
        guard avgAll > 0.01 else { return nil }

        // If blue > red (cool cast), warm up (positive temp). If red > blue (warm cast), cool slightly.
        let tempShift = ((avgB - avgR) / avgAll) * 1.45
        // If green > (r+b)/2 (green cast), nudge toward magenta (positive tint).
        let tintShift = ((avgG - (avgR + avgB) * 0.5) / avgAll) * 1.35

        return (
            temperature: clamp(tempShift * 0.65, min: -0.55, max: 0.55),
            tint: clamp(tintShift * 0.65, min: -0.40, max: 0.40)
        )
    }

    /// Detects lifted haze floor and restores clarity, contrast, saturation, and subtle sharpening.
    func computeAutoDehaze(for image: UIImage) -> BasicAdjustments? {
        guard let samples = samplePixels(from: image) else { return nil }
        let lumas = samples.map { 0.2126 * $0.r + 0.7152 * $0.g + 0.0722 * $0.b }.sorted()
        guard !lumas.isEmpty else { return nil }

        let p05 = lumas[Int(Double(lumas.count - 1) * 0.05)]
        let hazeStrength = clamp((p05 - 0.04) * 2.2, min: 0.25, max: 0.90)

        var adj = BasicAdjustments()
        adj.contrast = clamp(0.18 + hazeStrength * 0.26, min: 0.18, max: 0.48)
        adj.shadows = clamp(-0.12 - hazeStrength * 0.26, min: -0.42, max: -0.10)
        adj.highlights = clamp(-0.10 - hazeStrength * 0.12, min: -0.28, max: -0.05)
        adj.saturation = clamp(0.12 + hazeStrength * 0.18, min: 0.12, max: 0.34)
        adj.sharpen = clamp(0.18 + hazeStrength * 0.20, min: 0.16, max: 0.42)
        return adj
    }

    // MARK: - Sampling Helper

    private struct PixelRGB {
        let r: Double
        let g: Double
        let b: Double
    }

    private func samplePixels(from image: UIImage, side: Int = 64) -> [PixelRGB]? {
        guard let cg = image.cgImage else { return nil }
        let bytesPerRow = side * 4
        var buffer = [UInt8](repeating: 0, count: side * bytesPerRow)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &buffer,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))

        var out: [PixelRGB] = []
        out.reserveCapacity(side * side)
        for i in stride(from: 0, to: buffer.count, by: 4) {
            out.append(PixelRGB(
                r: Double(buffer[i]) / 255.0,
                g: Double(buffer[i + 1]) / 255.0,
                b: Double(buffer[i + 2]) / 255.0
            ))
        }
        return out
    }

    private func clamp(_ x: Double, min lo: Double, max hi: Double) -> Double {
        Swift.min(hi, Swift.max(lo, x))
    }
}
