import CoreGraphics
import UIKit

/// Performs gentle, natural on-device Liquify-style displacement warping driven by Vision face & body landmarks.
/// Optionally protects the background using the existing subject mask so straight lines outside the person stay straight.
final class PortraitWarpProcessor {
    static let shared = PortraitWarpProcessor()

    private init() {}

    /// Describes one localized inverse-mapping push field:
    /// For a destination pixel `p` within `radius` of `center`, the source coordinate shifts by `outward * weight`.
    private struct WarpField {
        let centerX: Float
        let centerY: Float
        let radius: Float
        /// Inverse-mapping shift vector `(dx, dy)` in pixel units (`src = dst + shift`).
        /// To slim (pull visually inward), supply the OUTWARD direction.
        let shiftX: Float
        let shiftY: Float
    }

    func applyWarp(
        to image: UIImage,
        settings: ReshapeSettings,
        landmarks: PortraitLandmarks,
        subjectMask: UIImage?
    ) -> UIImage? {
        guard settings.hasAnyWarp, let srcCG = image.cgImage else { return image }
        let width = srcCG.width
        let height = srcCG.height
        guard width > 8, height > 8 else { return image }

        let fields = buildWarpFields(
            settings: settings,
            landmarks: landmarks,
            width: Float(width),
            height: Float(height)
        )
        guard !fields.isEmpty else { return image }

        // Optional subject mask buffer for background protection
        var maskBuffer: [UInt8]?
        var maskW = 0
        var maskH = 0
        if settings.protectBackground, let maskCG = subjectMask?.cgImage {
            let maxSide = 256
            let scale = min(1.0, Float(maxSide) / Float(max(maskCG.width, maskCG.height)))
            maskW = max(1, Int(Float(maskCG.width) * scale))
            maskH = max(1, Int(Float(maskCG.height) * scale))
            maskBuffer = renderGrayscaleMask(maskCG, width: maskW, height: maskH)
        }

        // Compute coarse displacement grid for blazing-fast rendering even on full-res exports
        let gridCols = min(128, max(48, width / 12))
        let gridRows = min(128, max(48, height / 12))
        let gridCount = gridCols * gridRows
        var gridDX = [Float](repeating: 0, count: gridCount)
        var gridDY = [Float](repeating: 0, count: gridCount)

        let invCols = 1.0 / Float(max(1, gridCols - 1))
        let invRows = 1.0 / Float(max(1, gridRows - 1))

        for gy in 0..<gridRows {
            let py = Float(gy) * invRows * Float(height - 1)
            for gx in 0..<gridCols {
                let px = Float(gx) * invCols * Float(width - 1)

                var dx: Float = 0
                var dy: Float = 0

                for field in fields {
                    let rx = px - field.centerX
                    let ry = py - field.centerY
                    let distSq = rx * rx + ry * ry
                    let rSq = field.radius * field.radius
                    if distSq < rSq {
                        let t = 1.0 - sqrtf(distSq) / field.radius
                        // Smooth cubic falloff so transitions never pinch harshly
                        let w = t * t * (3.0 - 2.0 * t)
                        dx += field.shiftX * w
                        dy += field.shiftY * w
                    }
                }

                // Background protection: dampen displacement outside the subject silhouette
                // while keeping a soft rim right at the body/face edge so contours pull cleanly.
                if let mask = maskBuffer, (dx != 0 || dy != 0) {
                    let mx = min(maskW - 1, max(0, Int((px / Float(width)) * Float(maskW))))
                    let my = min(maskH - 1, max(0, Int((py / Float(height)) * Float(maskH))))
                    let mVal = Float(mask[my * maskW + mx]) / 255.0
                    let protection = min(1.0, max(0.0, (mVal - 0.02) / 0.38))
                    let smoothProtect = protection * protection * (3.0 - 2.0 * protection)
                    dx *= smoothProtect
                    dy *= smoothProtect
                }

                let idx = gy * gridCols + gx
                gridDX[idx] = dx
                gridDY[idx] = dy
            }
        }

        // Render source RGBA8 pixels
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        var srcPixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        guard let srcCtx = CGContext(
            data: &srcPixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return image }
        srcCtx.draw(srcCG, in: CGRect(x: 0, y: 0, width: width, height: height))

        var dstPixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        let maxX = Float(width - 1)
        let maxY = Float(height - 1)
        let gScaleX = Float(gridCols - 1) / max(1.0, maxX)
        let gScaleY = Float(gridRows - 1) / max(1.0, maxY)

        srcPixels.withUnsafeBufferPointer { srcPtr in
            dstPixels.withUnsafeMutableBufferPointer { dstPtr in
                guard let sBase = srcPtr.baseAddress, let dBase = dstPtr.baseAddress else { return }

                for y in 0..<height {
                    let fy = Float(y) * gScaleY
                    let gy0 = min(gridRows - 2, Int(fy))
                    let gy1 = gy0 + 1
                    let ty = fy - Float(gy0)
                    let rowOffset = y * bytesPerRow

                    for x in 0..<width {
                        let fx = Float(x) * gScaleX
                        let gx0 = min(gridCols - 2, Int(fx))
                        let gx1 = gx0 + 1
                        let tx = fx - Float(gx0)

                        let i00 = gy0 * gridCols + gx0
                        let i10 = i00 + 1
                        let i01 = gy1 * gridCols + gx0
                        let i11 = i01 + 1

                        let w00 = (1 - tx) * (1 - ty)
                        let w10 = tx * (1 - ty)
                        let w01 = (1 - tx) * ty
                        let w11 = tx * ty

                        let dx = gridDX[i00] * w00 + gridDX[i10] * w10 + gridDX[i01] * w01 + gridDX[i11] * w11
                        let dy = gridDY[i00] * w00 + gridDY[i10] * w10 + gridDY[i01] * w01 + gridDY[i11] * w11

                        let dstIdx = rowOffset + x * 4

                        if abs(dx) < 0.05 && abs(dy) < 0.05 {
                            dBase[dstIdx] = sBase[dstIdx]
                            dBase[dstIdx + 1] = sBase[dstIdx + 1]
                            dBase[dstIdx + 2] = sBase[dstIdx + 2]
                            dBase[dstIdx + 3] = sBase[dstIdx + 3]
                            continue
                        }

                        // Bilinear sample from clamped source coordinate
                        let sx = min(maxX, max(0.0, Float(x) + dx))
                        let sy = min(maxY, max(0.0, Float(y) + dy))
                        let x0 = Int(sx)
                        let y0 = Int(sy)
                        let x1 = min(width - 1, x0 + 1)
                        let y1 = min(height - 1, y0 + 1)
                        let ax = sx - Float(x0)
                        let ay = sy - Float(y0)

                        let p00 = (y0 * width + x0) * 4
                        let p10 = (y0 * width + x1) * 4
                        let p01 = (y1 * width + x0) * 4
                        let p11 = (y1 * width + x1) * 4

                        let b00 = (1 - ax) * (1 - ay)
                        let b10 = ax * (1 - ay)
                        let b01 = (1 - ax) * ay
                        let b11 = ax * ay

                        for c in 0..<4 {
                            let val = Float(sBase[p00 + c]) * b00
                                    + Float(sBase[p10 + c]) * b10
                                    + Float(sBase[p01 + c]) * b01
                                    + Float(sBase[p11 + c]) * b11
                            dBase[dstIdx + c] = UInt8(min(255.0, max(0.0, val)))
                        }
                    }
                }
            }
        }

        guard let outCtx = CGContext(
            data: &dstPixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ), let outCG = outCtx.makeImage() else {
            return image
        }
        return UIImage(cgImage: outCG, scale: 1.0, orientation: .up)
    }

    // MARK: - Build Warp Fields from Vision Landmarks

    private func buildWarpFields(
        settings: ReshapeSettings,
        landmarks: PortraitLandmarks,
        width: Float,
        height: Float
    ) -> [WarpField] {
        var fields: [WarpField] = []

        // 1. Face: 瘦脸 (faceSlim), 脸宽 (faceWidth), 下巴 (chinLength)
        let slimStrength = Float(settings.faceSlim)
        let widthStrength = Float(settings.faceWidth)
        let chinStrength = Float(settings.chinLength)

        if slimStrength > 0.001 || abs(widthStrength) > 0.001 || abs(chinStrength) > 0.001 {
            for face in landmarks.faces {
                let fw = Float(face.width) * width
                let fh = Float(face.height) * height
                let cx = Float(face.center.x) * width
                let cy = Float(face.center.y) * height
                let rawLX = Float(face.leftCheek.x) * width
                let rawLY = Float(face.leftCheek.y) * height
                let rawRX = Float(face.rightCheek.x) * width
                let rawRY = Float(face.rightCheek.y) * height
                // Extra spatial guard: ensure (lx, ly) is strictly the left side of the face
                let lx = rawLX <= rawRX ? rawLX : rawRX
                let ly = rawLX <= rawRX ? rawLY : rawRY
                let rx = rawLX <= rawRX ? rawRX : rawLX
                let ry = rawLX <= rawRX ? rawRY : rawLY
                let chinX = Float(face.chinTip.x) * width
                let chinY = Float(face.chinTip.y) * height

                // Combine 瘦脸 (inward only) and 脸宽 (negative narrows, positive widens)
                // Inverse mapping: to slim (pull visually inward), left side (x < cx) MUST sample
                // from further left (negative shiftX), right side (x > cx) from further right (positive shiftX).
                let combinedHorizontal = slimStrength * 0.092 + (-widthStrength) * 0.095
                if abs(combinedHorizontal) > 0.0005 {
                    let shiftMag = fw * combinedHorizontal
                    let cheekRadius = max(22.0, fw * 0.46)

                    // Left cheek -> negative shiftX samples further left (background pulls cheek inward -> slimmer)
                    let leftSign: Float = lx <= cx ? -1.0 : 1.0
                    fields.append(WarpField(
                        centerX: lx,
                        centerY: ly,
                        radius: cheekRadius,
                        shiftX: leftSign * shiftMag,
                        shiftY: -shiftMag * 0.12
                    ))
                    // Right cheek -> positive shiftX samples further right (background pulls cheek inward -> slimmer)
                    let rightSign: Float = rx >= cx ? 1.0 : -1.0
                    fields.append(WarpField(
                        centerX: rx,
                        centerY: ry,
                        radius: cheekRadius,
                        shiftX: rightSign * shiftMag,
                        shiftY: -shiftMag * 0.12
                    ))

                    // Subtle lower-jaw taper when slimming
                    if slimStrength > 0.01 {
                        let jawShift = fw * slimStrength * 0.056
                        let jawRadius = max(18.0, fw * 0.35)
                        let ljx = (lx + chinX) * 0.5
                        let ljy = (ly + chinY) * 0.5
                        let rjx = (rx + chinX) * 0.5
                        let rjy = (ry + chinY) * 0.5
                        fields.append(WarpField(
                            centerX: ljx,
                            centerY: ljy,
                            radius: jawRadius,
                            shiftX: (ljx <= cx ? -1.0 : 1.0) * jawShift,
                            shiftY: -jawShift * 0.08
                        ))
                        fields.append(WarpField(
                            centerX: rjx,
                            centerY: rjy,
                            radius: jawRadius,
                            shiftX: (rjx >= cx ? 1.0 : -1.0) * jawShift,
                            shiftY: -jawShift * 0.08
                        ))
                    }
                }

                // 下巴: positive elongates slightly downward (src samples higher -> negative dy)
                if abs(chinStrength) > 0.001 {
                    let chinRadius = max(20.0, fw * 0.38)
                    let shiftY = -fh * chinStrength * 0.055
                    fields.append(WarpField(
                        centerX: chinX,
                        centerY: min(height - 1, chinY + fh * 0.04),
                        radius: chinRadius,
                        shiftX: 0,
                        shiftY: shiftY
                    ))
                    // Slight taper at jaw corners when lengthening chin
                    if chinStrength > 0.05 {
                        let taper = fw * chinStrength * 0.025
                        fields.append(WarpField(
                            centerX: (cx + lx) * 0.5 - fw * 0.12,
                            centerY: chinY - fh * 0.06,
                            radius: max(16.0, fw * 0.28),
                            shiftX: -taper,
                            shiftY: 0
                        ))
                        fields.append(WarpField(
                            centerX: (cx + rx) * 0.5 + fw * 0.12,
                            centerY: chinY - fh * 0.06,
                            radius: max(16.0, fw * 0.28),
                            shiftX: taper,
                            shiftY: 0
                        ))
                    }
                }
            }
        }

        // 2. Body: 瘦腰 / 腰部塑形, 瘦腿 / 腿部塑形, 瘦手臂
        let waistCombined = Float(settings.waistSlim) * 0.085 + Float(settings.waistShape) * 0.085
        let legCombined = Float(settings.legSlim) * 0.075 + Float(settings.legShape) * 0.070
        let armStrength = Float(settings.armSlim) * 0.075

        for body in landmarks.bodies {
            let torsoW = Float(body.torsoWidth) * width

            // Waist bilateral inward pull
            if abs(waistCombined) > 0.001,
               let sc = body.shoulderCenter,
               let hc = body.hipCenter {
                let wx = Float(sc.x * 0.42 + hc.x * 0.58) * width
                let wy = Float(sc.y * 0.42 + hc.y * 0.58) * height
                let radius = max(30.0, torsoW * 0.52)
                let shift = torsoW * waistCombined
                // Left side of waist pulled right (src shifted left)
                fields.append(WarpField(centerX: wx - torsoW * 0.36, centerY: wy, radius: radius, shiftX: -shift, shiftY: 0))
                // Right side of waist pulled left (src shifted right)
                fields.append(WarpField(centerX: wx + torsoW * 0.36, centerY: wy, radius: radius, shiftX: shift, shiftY: 0))
            }

            // Legs bilateral inward pull around thigh & calf midpoints
            if abs(legCombined) > 0.001 {
                let legWidth = max(24.0, torsoW * 0.46)
                appendSegmentSlimFields(
                    from: body.leftHip, to: body.leftKnee,
                    thickness: legWidth, strength: legCombined,
                    width: width, height: height, into: &fields
                )
                appendSegmentSlimFields(
                    from: body.rightHip, to: body.rightKnee,
                    thickness: legWidth, strength: legCombined,
                    width: width, height: height, into: &fields
                )
                appendSegmentSlimFields(
                    from: body.leftKnee, to: body.leftAnkle,
                    thickness: legWidth * 0.78, strength: legCombined * 0.85,
                    width: width, height: height, into: &fields
                )
                appendSegmentSlimFields(
                    from: body.rightKnee, to: body.rightAnkle,
                    thickness: legWidth * 0.78, strength: legCombined * 0.85,
                    width: width, height: height, into: &fields
                )
            }

            // Arms bilateral inward pull around upper arm & forearm
            if armStrength > 0.001 {
                let armWidth = max(18.0, torsoW * 0.28)
                appendSegmentSlimFields(
                    from: body.leftShoulder, to: body.leftElbow,
                    thickness: armWidth, strength: armStrength,
                    width: width, height: height, into: &fields
                )
                appendSegmentSlimFields(
                    from: body.rightShoulder, to: body.rightElbow,
                    thickness: armWidth, strength: armStrength,
                    width: width, height: height, into: &fields
                )
                appendSegmentSlimFields(
                    from: body.leftElbow, to: body.leftWrist,
                    thickness: armWidth * 0.78, strength: armStrength * 0.8,
                    width: width, height: height, into: &fields
                )
                appendSegmentSlimFields(
                    from: body.rightElbow, to: body.rightWrist,
                    thickness: armWidth * 0.78, strength: armStrength * 0.8,
                    width: width, height: height, into: &fields
                )
            }
        }

        return fields
    }

    private func appendSegmentSlimFields(
        from startOpt: CGPoint?,
        to endOpt: CGPoint?,
        thickness: Float,
        strength: Float,
        width: Float,
        height: Float,
        into fields: inout [WarpField]
    ) {
        guard let s = startOpt, let e = endOpt else { return }
        let sx = Float(s.x) * width
        let sy = Float(s.y) * height
        let ex = Float(e.x) * width
        let ey = Float(e.y) * height
        let dx = ex - sx
        let dy = ey - sy
        let len = hypotf(dx, dy)
        guard len > 12.0 else { return }

        // Unit normal perpendicular to the limb axis
        let nx = -dy / len
        let ny = dx / len
        let mx = (sx + ex) * 0.5
        let my = (sy + ey) * 0.5
        let radius = max(18.0, min(len * 0.65, thickness * 1.15))
        let shift = thickness * strength

        // Positive normal side: src shifted outward (+n)
        fields.append(WarpField(
            centerX: mx + nx * thickness * 0.42,
            centerY: my + ny * thickness * 0.42,
            radius: radius,
            shiftX: nx * shift,
            shiftY: ny * shift
        ))
        // Negative normal side: src shifted outward (-n)
        fields.append(WarpField(
            centerX: mx - nx * thickness * 0.42,
            centerY: my - ny * thickness * 0.42,
            radius: radius,
            shiftX: -nx * shift,
            shiftY: -ny * shift
        ))
    }

    private func renderGrayscaleMask(_ cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }
}
