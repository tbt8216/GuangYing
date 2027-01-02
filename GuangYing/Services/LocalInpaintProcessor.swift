import CoreGraphics
import CoreImage
import UIKit

/// 100% on-device brush mask rendering & multi-scale pull-push diffusion inpainting for local object removal.
final class LocalInpaintProcessor {
    static let shared = LocalInpaintProcessor()

    private init() {}

    // MARK: - Stroke Mask Rasterizer (shared by 局部去瑕 & 本地移除)

    /// Rasterizes normalized `[0, 1]^2` brush strokes (top-left UIKit origin) into a grayscale mask `UIImage`.
    /// When `respectProtectStrokes` is true, `.isProtect == true` strokes carve black holes out of the mask.
    func rasterizeMask(
        strokes: [NormalizedBrushStroke],
        size: CGSize,
        respectProtectStrokes: Bool
    ) -> UIImage? {
        let w = max(1, Int(size.width.rounded()))
        let h = max(1, Int(size.height.rounded()))
        let minDim = CGFloat(min(w, h))

        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        // Start fully black
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Flip to top-left coordinate system so normalized UIKit points match directly
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        // First draw all active heal/remove strokes in white
        for stroke in strokes where !stroke.isProtect {
            drawStroke(stroke, color: 1.0, width: CGFloat(w), height: CGFloat(h), minDim: minDim, in: ctx)
        }

        // Then carve out protect strokes in black (for 局部去瑕)
        if respectProtectStrokes {
            for stroke in strokes where stroke.isProtect {
                drawStroke(stroke, color: 0.0, width: CGFloat(w), height: CGFloat(h), minDim: minDim, in: ctx)
            }
        }

        guard let cg = ctx.makeImage() else { return nil }
        return UIImage(cgImage: cg, scale: 1.0, orientation: .up)
    }

    private func drawStroke(
        _ stroke: NormalizedBrushStroke,
        color: CGFloat,
        width: CGFloat,
        height: CGFloat,
        minDim: CGFloat,
        in ctx: CGContext
    ) {
        guard let first = stroke.points.first else { return }
        let diameter = max(4.0, stroke.radius * minDim * 2.0)

        if stroke.points.count == 1 {
            ctx.setFillColor(gray: color, alpha: 1.0)
            let p = CGPoint(x: first.x * width, y: first.y * height)
            ctx.fillEllipse(in: CGRect(x: p.x - diameter * 0.5, y: p.y - diameter * 0.5, width: diameter, height: diameter))
            return
        }

        ctx.setStrokeColor(gray: color, alpha: 1.0)
        ctx.setLineWidth(diameter)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: first.x * width, y: first.y * height))
        for pt in stroke.points.dropFirst() {
            ctx.addLine(to: CGPoint(x: pt.x * width, y: pt.y * height))
        }
        ctx.strokePath()
    }

    // MARK: - Local Multi-Scale Pull-Push Diffusion Inpainting

    /// Fills painted mask regions seamlessly using surrounding pixel colors via a pull-push Gaussian pyramid
    /// followed by Gauss-Seidel harmonic boundary smoothing and subtle luminance micro-grain matching.
    func inpaint(image: UIImage, strokes: [NormalizedBrushStroke]) -> UIImage? {
        guard !strokes.isEmpty, let srcCG = image.cgImage else { return image }
        let fullW = srcCG.width
        let fullH = srcCG.height
        guard fullW > 8, fullH > 8 else { return image }

        // Compute normalized bounding box of all strokes for fast localized processing
        let padFactor: CGFloat = 0.14
        var minNX: CGFloat = 1, minNY: CGFloat = 1, maxNX: CGFloat = 0, maxNY: CGFloat = 0
        for stroke in strokes where !stroke.isProtect {
            let rNorm = stroke.radius * CGFloat(min(fullW, fullH))
            let rx = rNorm / CGFloat(fullW) + 0.015
            let ry = rNorm / CGFloat(fullH) + 0.015
            for p in stroke.points {
                minNX = min(minNX, p.x - rx)
                minNY = min(minNY, p.y - ry)
                maxNX = max(maxNX, p.x + rx)
                maxNY = max(maxNY, p.y + ry)
            }
        }
        guard maxNX > minNX, maxNY > minNY else { return image }

        // Expand slightly for clean surrounding context
        minNX = max(0, minNX - padFactor)
        minNY = max(0, minNY - padFactor)
        maxNX = min(1, maxNX + padFactor)
        maxNY = min(1, maxNY + padFactor)

        let roiX = max(0, Int((minNX * CGFloat(fullW)).rounded(.down)))
        let roiY = max(0, Int((minNY * CGFloat(fullH)).rounded(.down)))
        let roiW = min(fullW - roiX, max(8, Int(((maxNX - minNX) * CGFloat(fullW)).rounded(.up))))
        let roiH = min(fullH - roiY, max(8, Int(((maxNY - minNY) * CGFloat(fullH)).rounded(.up))))
        let roiRect = CGRect(x: roiX, y: roiY, width: roiW, height: roiH)

        // Work at a bounded patch resolution (max 512px) for speed & smooth diffusion on device
        let maxWorkDim: CGFloat = 512
        let workScale = min(1.0, maxWorkDim / CGFloat(max(roiW, roiH)))
        let workW = max(8, Int((CGFloat(roiW) * workScale).rounded()))
        let workH = max(8, Int((CGFloat(roiH) * workScale).rounded()))

        // Rasterize full mask, then crop ROI to workW x workH
        guard let fullMaskImage = rasterizeMask(strokes: strokes, size: CGSize(width: fullW, height: fullH), respectProtectStrokes: false),
              let fullMaskCG = fullMaskImage.cgImage,
              let roiMaskCG = fullMaskCG.cropping(to: roiRect),
              let roiColorCG = srcCG.cropping(to: roiRect) else {
            return image
        }

        guard var rgb = renderRGBABuffer(roiColorCG, width: workW, height: workH),
              let rawMask = renderGrayBuffer(roiMaskCG, width: workW, height: workH) else {
            return image
        }

        // Convert to Float pyramid base (R, G, B, validWeight)
        let count = workW * workH
        var base = [Float](repeating: 0, count: count * 4)
        var hole = [Bool](repeating: false, count: count)

        for i in 0..<count {
            let isHole = rawMask[i] > 60
            hole[i] = isHole
            if !isHole {
                let p = i * 4
                base[p] = Float(rgb[p])
                base[p + 1] = Float(rgb[p + 1])
                base[p + 2] = Float(rgb[p + 2])
                base[p + 3] = 1.0
            }
        }

        // Pull phase: build downsample pyramid propagating valid boundary pixels inward
        struct Level {
            let w: Int
            let h: Int
            var data: [Float] // premultiplied (r*a, g*a, b*a, a)
        }
        var pyramid: [Level] = [Level(w: workW, h: workH, data: base)]

        while let last = pyramid.last, last.w > 4 && last.h > 4 {
            let nw = max(1, (last.w + 1) / 2)
            let nh = max(1, (last.h + 1) / 2)
            var next = [Float](repeating: 0, count: nw * nh * 4)

            for y in 0..<nh {
                for x in 0..<nw {
                    var sr: Float = 0, sg: Float = 0, sb: Float = 0, sa: Float = 0
                    for dy in 0..<2 {
                        let sy = min(last.h - 1, y * 2 + dy)
                        for dx in 0..<2 {
                            let sx = min(last.w - 1, x * 2 + dx)
                            let si = (sy * last.w + sx) * 4
                            let a = last.data[si + 3]
                            if a > 0.001 {
                                sr += last.data[si]
                                sg += last.data[si + 1]
                                sb += last.data[si + 2]
                                sa += a
                            }
                        }
                    }
                    let di = (y * nw + x) * 4
                    if sa > 0.001 {
                        // Normalize weight to [0, 1] softly so valid regions propagate steadily
                        let norm = 1.0 / sa
                        next[di] = sr * norm
                        next[di + 1] = sg * norm
                        next[di + 2] = sb * norm
                        next[di + 3] = 1.0
                    }
                }
            }
            pyramid.append(Level(w: nw, h: nh, data: next))
        }

        // Push phase: propagate coarse filled colors back down into hole pixels
        for levelIdx in stride(from: pyramid.count - 2, through: 0, by: -1) {
            let coarse = pyramid[levelIdx + 1]
            let fw = pyramid[levelIdx].w
            let fh = pyramid[levelIdx].h
            var fine = pyramid[levelIdx].data

            for y in 0..<fh {
                let cy = min(coarse.h - 1, y / 2)
                for x in 0..<fw {
                    let fi = (y * fw + x) * 4
                    if fine[fi + 3] < 0.5 {
                        let ci = (cy * coarse.w + min(coarse.w - 1, x / 2)) * 4
                        if coarse.data[ci + 3] > 0.001 {
                            fine[fi] = coarse.data[ci]
                            fine[fi + 1] = coarse.data[ci + 1]
                            fine[fi + 2] = coarse.data[ci + 2]
                            fine[fi + 3] = 1.0
                        }
                    }
                }
            }
            pyramid[levelIdx].data = fine
        }

        var filled = pyramid[0].data

        // Harmonic boundary smoothing (Gauss-Seidel passes strictly inside hole pixels)
        let passes = 18
        for _ in 0..<passes {
            for y in 1..<(workH - 1) {
                let row = y * workW
                for x in 1..<(workW - 1) {
                    let idx = row + x
                    guard hole[idx] else { continue }
                    let p = idx * 4
                    let l = (idx - 1) * 4
                    let r = (idx + 1) * 4
                    let u = (idx - workW) * 4
                    let d = (idx + workW) * 4
                    filled[p] = (filled[l] + filled[r] + filled[u] + filled[d]) * 0.25
                    filled[p + 1] = (filled[l + 1] + filled[r + 1] + filled[u + 1] + filled[d + 1]) * 0.25
                    filled[p + 2] = (filled[l + 2] + filled[r + 2] + filled[u + 2] + filled[d + 2]) * 0.25
                }
            }
        }

        // Write back filled pixels into ROI RGBA buffer with subtle deterministic micro-grain inside hole
        for i in 0..<count {
            guard hole[i] else { continue }
            let p = i * 4
            // Lightweight hash noise (±2.5 / 255) so flat areas blend naturally
            let hVal = Float((i &* 1103515245 &+ 12345) & 0xFF) / 255.0 - 0.5
            let grain = hVal * 5.0
            rgb[p] = UInt8(min(255, max(0, (filled[p] + grain).rounded())))
            rgb[p + 1] = UInt8(min(255, max(0, (filled[p + 1] + grain).rounded())))
            rgb[p + 2] = UInt8(min(255, max(0, (filled[p + 2] + grain).rounded())))
            rgb[p + 3] = 255
        }

        guard let patchCG = makeCGImage(from: &rgb, width: workW, height: workH) else {
            return image
        }

        // Composite repaired patch back onto full-resolution original using a softly feathered mask
        let baseCI = CIImage(cgImage: srcCG)
        let fullExtent = baseCI.extent
        let patchCI = CIImage(cgImage: patchCG)
            .transformed(by: CGAffineTransform(scaleX: CGFloat(roiW) / CGFloat(workW), y: CGFloat(roiH) / CGFloat(workH)))
            .transformed(by: CGAffineTransform(translationX: CGFloat(roiX), y: CGFloat(fullH - roiY - roiH)))

        let compositedPatch = patchCI.composited(over: baseCI).cropped(to: fullExtent)

        let featherRadius = max(2.0, min(CGFloat(fullW), CGFloat(fullH)) * 0.006)
        let softMask = CIImage(cgImage: fullMaskCG)
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: featherRadius])
            .cropped(to: fullExtent)

        guard let blended = CIFilter(name: "CIBlendWithMask", parameters: [
            kCIInputImageKey: compositedPatch,
            kCIInputBackgroundImageKey: baseCI,
            kCIInputMaskImageKey: softMask
        ])?.outputImage?.cropped(to: fullExtent) else {
            return image
        }

        let context = ImageProcessor.shared.context
        guard let outCG = context.createCGImage(blended, from: fullExtent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) else {
            return image
        }
        return UIImage(cgImage: outCG, scale: 1.0, orientation: .up)
    }

    // MARK: - Pixel Buffer Helpers

    private func renderRGBABuffer(_ cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }

    private func renderGrayBuffer(_ cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: width * height)
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }

    private func makeCGImage(from buffer: inout [UInt8], width: Int, height: Int) -> CGImage? {
        let bytesPerRow = width * 4
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        return ctx.makeImage()
    }
}
