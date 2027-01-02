import CoreImage
import UIKit

/// Stateless Core Image rendering engine shared by single editor, filter thumbnails, batch mode, and exporter.
final class ImageProcessor {
    static let shared = ImageProcessor()

    let context: CIContext
    private let workingColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private let cubeGenerator = ColorCubeGenerator.shared

    private init() {
        self.context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .useSoftwareRenderer: false,
            .cacheIntermediates: true
        ])
    }

    // MARK: - Loading & Normalization

    /// Decodes image data and redraws it with `.up` orientation so pixel coordinates match UI display.
    static func normalizedImage(from data: Data) -> UIImage? {
        guard let raw = UIImage(data: data) else { return nil }
        return normalizeOrientation(raw)
    }

    static func normalizeOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up, image.cgImage != nil {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let size = CGSize(
            width: max(1, image.size.width * image.scale),
            height: max(1, image.size.height * image.scale)
        )
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Downscales a UIImage so its longest edge is at most `maxDimension` pixels (returns original if already smaller).
    static func downscaledImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let longest = max(pixelWidth, pixelHeight)
        guard longest > maxDimension, longest > 0 else { return image }

        let ratio = maxDimension / longest
        let targetSize = CGSize(
            width: max(1, (pixelWidth * ratio).rounded()),
            height: max(1, (pixelHeight * ratio).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// Returns the transformed image size (before normalized crop) for a given base size and geometry.
    static func transformedCanvasSize(baseSize: CGSize, geometry: CropGeometry) -> CGSize {
        let isRotated = geometry.quarterTurns % 2 == 1
        return isRotated ? CGSize(width: baseSize.height, height: baseSize.width) : baseSize
    }

    /// Returns the exact output pixel size after geometry + crop.
    static func outputPixelSize(originalSize: CGSize, geometry: CropGeometry, preserveOriginalSize: Bool, maxDimension: CGFloat) -> CGSize {
        let canvas = transformedCanvasSize(baseSize: originalSize, geometry: geometry)
        let cropped = CGSize(
            width: max(1, (canvas.width * geometry.normalizedRect.width).rounded()),
            height: max(1, (canvas.height * geometry.normalizedRect.height).rounded())
        )
        if preserveOriginalSize { return cropped }
        let longest = max(cropped.width, cropped.height)
        guard longest > maxDimension, longest > 0 else { return cropped }
        let ratio = maxDimension / longest
        return CGSize(
            width: max(1, (cropped.width * ratio).rounded()),
            height: max(1, (cropped.height * ratio).rounded())
        )
    }

    // MARK: - Full Render Pipeline

    /// Renders a photo with complete edit state.
    /// - Parameters:
    ///   - baseImage: Orientation-normalized image.
    ///   - state: Current edit state.
    ///   - subjectMask: Optional grayscale mask image aligned with `baseImage`.
    ///   - showMaskOverlay: If true, composites a translucent tinted preview of the active mask region.
    ///   - overlayTarget: Whether to highlight `.subject` or `.background`.
    ///   - applyCrop: Pass `false` when displaying the Crop tab so the full frame remains visible under the crop box.
    func render(
        baseImage: UIImage,
        state: EditState,
        subjectMask: UIImage? = nil,
        landmarks: PortraitLandmarks? = nil,
        showMaskOverlay: Bool = false,
        overlayTarget: MaskTarget = .subject,
        applyCrop: Bool = true
    ) -> UIImage? {
        // 0a. Local object removal (pull-push pyramid inpainting) when strokes exist
        var workingBase = baseImage
        if !state.removalStrokes.isEmpty {
            if let inpainted = LocalInpaintProcessor.shared.inpaint(image: workingBase, strokes: state.removalStrokes) {
                workingBase = inpainted
            }
        }

        // 0b. Portrait slimming & reshaping (Vision landmark displacement warp with optional background protection)
        if state.reshape.hasAnyWarp, let lm = landmarks, (lm.hasFace || lm.hasBody) {
            if let warped = PortraitWarpProcessor.shared.applyWarp(
                to: workingBase,
                settings: state.reshape,
                landmarks: lm,
                subjectMask: subjectMask
            ) {
                workingBase = warped
            }
        }

        guard let ciBase = makeCIImage(from: workingBase) else { return nil }
        let extent = ciBase.extent
        guard !extent.isEmpty else { return nil }

        var output = ciBase

        // 1. Local brush retouch (手画局部去瑕，支持保护笔)
        if !state.retouchStrokes.isEmpty {
            output = applyRetouchStrokes(to: output, strokes: state.retouchStrokes, baseExtent: extent)
        }

        // 2. Subject / background selective adjustments (in original un-cropped coordinates)
        if let maskImage = subjectMask, state.mask.hasAdjustments {
            if let maskCI = scaledMaskCIImage(from: maskImage, targetExtent: extent, invert: state.mask.invertMask) {
                output = applySubjectMaskAdjustments(to: output, mask: maskCI, settings: state.mask)
            }
        }

        // 3. Portrait beauty (skin-tone-aware edge-preserving 磨皮 & 美白)
        if !state.beauty.isDefault {
            output = applyBeauty(to: output, settings: state.beauty, baseExtent: extent)
        }

        // 4. Basic adjustments (10 sliders)
        if !state.adjustments.isDefault {
            output = applyBasicAdjustments(to: output, adjustments: state.adjustments, baseExtent: extent)
        }

        // 5. Filter preset + intensity / glow / exposure sliders
        let needsFilterStage = state.selectedFilterID != FilterPreset.originalID && state.filterIntensity > 0.001
        let needsFilterExtras = state.filterGlow > 0.001 || abs(state.filterExposure) > 0.001
        if needsFilterStage || needsFilterExtras {
            let preset = FilterPreset.preset(withID: state.selectedFilterID)
            output = applyFilter(
                preset: preset,
                intensity: state.filterIntensity,
                extraGlow: state.filterGlow,
                extraExposure: state.filterExposure,
                to: output,
                baseExtent: extent
            )
        }

        // 6. Lens blur (镜头模糊：主体清晰背景虚化)
        if !state.lensBlur.isDefault, let maskImage = subjectMask {
            if let maskCI = scaledMaskCIImage(from: maskImage, targetExtent: extent, invert: false) {
                output = applyLensBlur(to: output, mask: maskCI, settings: state.lensBlur, baseExtent: extent)
            }
        }

        // 7. Optional mask visualization overlay
        if showMaskOverlay, let maskImage = subjectMask {
            if let maskCI = scaledMaskCIImage(from: maskImage, targetExtent: extent, invert: state.mask.invertMask) {
                output = compositeMaskOverlay(over: output, mask: maskCI, target: overlayTarget)
            }
        }

        // 8. Geometry transforms: rotate 90°, flip, straighten
        output = applyGeometryTransforms(to: output, geometry: state.crop)

        // 9. Normalized crop rect
        if applyCrop {
            output = applyCropRect(to: output, normalizedRect: state.crop.normalizedRect)
        }

        return renderToUIImage(output)
    }

    /// Lightweight filter-only render used for filter thumbnails and batch previews.
    func renderFilterOnly(
        baseImage: UIImage,
        preset: FilterPreset,
        intensity: Double,
        extraGlow: Double = 0.0,
        extraExposure: Double = 0.0
    ) -> UIImage? {
        guard let ciBase = makeCIImage(from: baseImage) else { return nil }
        let needsFilter = !preset.isOriginal && intensity > 0.001
        let needsExtras = extraGlow > 0.001 || abs(extraExposure) > 0.001
        guard needsFilter || needsExtras else { return baseImage }
        let output = applyFilter(
            preset: preset,
            intensity: intensity,
            extraGlow: extraGlow,
            extraExposure: extraExposure,
            to: ciBase,
            baseExtent: ciBase.extent
        )
        return renderToUIImage(output)
    }

    // MARK: - Stage 1: Subject / Background Mask Adjustments

    private func applySubjectMaskAdjustments(to image: CIImage, mask: CIImage, settings: MaskAdjustments) -> CIImage {
        let extent = image.extent

        var subjectBranch = image
        if abs(settings.subjectExposure) > 0.001 {
            subjectBranch = applyExposure(subjectBranch, ev: settings.subjectExposure)
        }
        if abs(settings.subjectSaturation) > 0.001 {
            subjectBranch = applyColorControls(subjectBranch, saturation: 1.0 + settings.subjectSaturation, contrast: 1.0)
        }

        var backgroundBranch = image
        if abs(settings.backgroundExposure) > 0.001 {
            backgroundBranch = applyExposure(backgroundBranch, ev: settings.backgroundExposure)
        }
        if abs(settings.backgroundSaturation) > 0.001 {
            backgroundBranch = applyColorControls(backgroundBranch, saturation: 1.0 + settings.backgroundSaturation, contrast: 1.0)
        }

        // Slightly feather mask edges so exposure/saturation shifts blend naturally
        let featherRadius = max(1.0, min(extent.width, extent.height) * 0.004)
        let featheredMask = mask
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: featherRadius])
            .cropped(to: extent)

        guard let blended = CIFilter(name: "CIBlendWithMask", parameters: [
            kCIInputImageKey: subjectBranch,
            kCIInputBackgroundImageKey: backgroundBranch,
            kCIInputMaskImageKey: featheredMask
        ])?.outputImage?.cropped(to: extent) else {
            return image
        }
        return blended
    }

    private func compositeMaskOverlay(over image: CIImage, mask: CIImage, target: MaskTarget) -> CIImage {
        let extent = image.extent
        let activeMask: CIImage
        if target == .subject {
            activeMask = mask
        } else {
            activeMask = mask.applyingFilter("CIColorInvert").cropped(to: extent)
        }

        let overlayColor: CIColor
        if target == .subject {
            // Translucent warm amber overlay on subject
            overlayColor = CIColor(red: 0.96, green: 0.72, blue: 0.22, alpha: 0.48)
        } else {
            // Translucent cyan-blue overlay on background
            overlayColor = CIColor(red: 0.20, green: 0.68, blue: 0.98, alpha: 0.46)
        }

        let solidColor = CIImage(color: overlayColor).cropped(to: extent)
        let tintedOver = solidColor.composited(over: image).cropped(to: extent)

        return CIFilter(name: "CIBlendWithMask", parameters: [
            kCIInputImageKey: tintedOver,
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: activeMask
        ])?.outputImage?.cropped(to: extent) ?? image
    }

    private func scaledMaskCIImage(from maskImage: UIImage, targetExtent: CGRect, invert: Bool) -> CIImage? {
        guard let rawMask = makeCIImage(from: maskImage) else { return nil }
        let mExtent = rawMask.extent
        guard mExtent.width > 0, mExtent.height > 0 else { return nil }

        let scaleX = targetExtent.width / mExtent.width
        let scaleY = targetExtent.height / mExtent.height
        var scaled = rawMask
            .transformed(by: CGAffineTransform(translationX: -mExtent.minX, y: -mExtent.minY))
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .transformed(by: CGAffineTransform(translationX: targetExtent.minX, y: targetExtent.minY))
            .cropped(to: targetExtent)

        if invert {
            scaled = scaled.applyingFilter("CIColorInvert").cropped(to: targetExtent)
        }
        return scaled
    }

    // MARK: - Stage 2: Portrait Beauty (磨皮 & 美白)

    private func applyBeauty(to image: CIImage, settings: BeautySettings, baseExtent: CGRect) -> CIImage {
        guard let skinMask = createSkinToneMask(for: image, baseExtent: baseExtent) else {
            return image
        }
        var current = image
        let minDim = max(1, min(baseExtent.width, baseExtent.height))

        // 1. 磨皮: skin-gated noise reduction + gentle Gaussian softening + subtle texture retention
        if settings.smoothing > 0.001 {
            let s = settings.smoothing
            let blurRadius = max(1.2, minDim * (0.004 + s * 0.011))

            let denoised = current
                .applyingFilter("CINoiseReduction", parameters: [
                    "inputNoiseLevel": 0.015 + s * 0.045,
                    "inputSharpness": 0.28 * (1.0 - s * 0.5)
                ])
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])
                .cropped(to: baseExtent)

            // Mix smoothed skin according to strength so natural pores remain at moderate settings
            let smoothMask = skinMask.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: CGFloat(s * 0.90), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(s * 0.90), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(s * 0.90), w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ]).cropped(to: baseExtent)

            if let smoothed = CIFilter(name: "CIBlendWithMask", parameters: [
                kCIInputImageKey: denoised,
                kCIInputBackgroundImageKey: current,
                kCIInputMaskImageKey: smoothMask
            ])?.outputImage?.cropped(to: baseExtent) {
                current = smoothed
            }
        }

        // 2. 美白: bright, fresh, translucent lift gated mainly to skin tones with subtle overall cohesion
        if settings.whitening > 0.001 {
            let w = settings.whitening
            var brightened = applyExposure(current, ev: w * 0.52)
            brightened = brightened.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0.0, y: 0.0),
                "inputPoint1": CIVector(x: 0.25, y: 0.25 + w * 0.055),
                "inputPoint2": CIVector(x: 0.50, y: 0.50 + w * 0.075),
                "inputPoint3": CIVector(x: 0.75, y: 0.75 + w * 0.045),
                "inputPoint4": CIVector(x: 1.0, y: 1.0)
            ])
            // Slight cool-ivory balance to reduce yellow cast while staying natural
            brightened = brightened.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500.0 - w * 450.0, y: -w * 8.0),
                "inputTargetNeutral": CIVector(x: 6500.0, y: 0.0)
            ])
            brightened = applyColorControls(brightened, saturation: 1.0 - w * 0.08, contrast: 1.0)
            brightened = brightened.cropped(to: baseExtent)

            let whitenMask = skinMask.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: CGFloat(0.22 + w * 0.72), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(0.22 + w * 0.72), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(0.22 + w * 0.72), w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: CGFloat(w * 0.14), y: CGFloat(w * 0.14), z: CGFloat(w * 0.14), w: 0)
            ]).cropped(to: baseExtent)

            if let whitened = CIFilter(name: "CIBlendWithMask", parameters: [
                kCIInputImageKey: brightened,
                kCIInputBackgroundImageKey: current,
                kCIInputMaskImageKey: whitenMask
            ])?.outputImage?.cropped(to: baseExtent) {
                current = whitened
            }
        }

        return current
    }

    private func createSkinToneMask(for image: CIImage, baseExtent: CGRect) -> CIImage? {
        let data = cubeGenerator.skinMaskCube()
        let dim = cubeGenerator.skinMaskCubeDimension
        guard let rawMask = CIFilter(name: "CIColorCubeWithColorSpace", parameters: [
            kCIInputImageKey: image,
            "inputCubeDimension": dim,
            "inputCubeData": data,
            "inputColorSpace": workingColorSpace
        ])?.outputImage?.cropped(to: baseExtent) else {
            return nil
        }

        // Feather mask gently so transitions between skin and hair/clothing are seamless
        let feather = max(1.5, min(baseExtent.width, baseExtent.height) * 0.005)
        return rawMask
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: feather])
            .cropped(to: baseExtent)
    }

    // MARK: - Stage 3: Basic Adjustments (10 sliders)

    private func applyBasicAdjustments(to image: CIImage, adjustments a: BasicAdjustments, baseExtent: CGRect) -> CIImage {
        var current = image

        // 1. 曝光
        if abs(a.exposure) > 0.001 {
            current = applyExposure(current, ev: a.exposure)
        }

        // 2. 色温 & 色调
        if abs(a.temperature) > 0.001 || abs(a.tint) > 0.001 {
            let sourceTemp = 6500.0 + a.temperature * 2600.0
            let sourceTint = -a.tint * 65.0
            current = current.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: sourceTemp, y: sourceTint),
                "inputTargetNeutral": CIVector(x: 6500.0, y: 0.0)
            ])
        }

        // 3. 高光 & 阴影
        if abs(a.highlights) > 0.001 || abs(a.shadows) > 0.001 {
            let highlightAmount = a.highlights < 0 ? max(0.0, 1.0 + a.highlights * 0.85) : 1.0
            current = current.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputHighlightAmount": highlightAmount,
                "inputShadowAmount": a.shadows
            ])

            // When highlights slider is positive, gently lift upper midtones & highlights with tone curve
            if a.highlights > 0.001 {
                let lift = a.highlights * 0.14
                current = current.applyingFilter("CIToneCurve", parameters: [
                    "inputPoint0": CIVector(x: 0.0, y: 0.0),
                    "inputPoint1": CIVector(x: 0.25, y: 0.25),
                    "inputPoint2": CIVector(x: 0.50, y: 0.50 + lift * 0.25),
                    "inputPoint3": CIVector(x: 0.75, y: min(0.98, 0.75 + lift)),
                    "inputPoint4": CIVector(x: 1.0, y: 1.0)
                ])
            }
        }

        // 4. 对比度 & 饱和度
        if abs(a.contrast) > 0.001 || abs(a.saturation) > 0.001 {
            let contrastValue = a.contrast >= 0 ? (1.0 + a.contrast * 0.65) : (1.0 + a.contrast * 0.45)
            let saturationValue = max(0.0, 1.0 + a.saturation)
            current = applyColorControls(current, saturation: saturationValue, contrast: contrastValue)
        }

        // 5. 锐化
        if a.sharpen > 0.001 {
            current = applySharpen(current, amount: a.sharpen, baseExtent: baseExtent)
        }

        // 6. 颗粒
        if a.grain > 0.001 {
            current = applyGrain(current, amount: a.grain, baseExtent: baseExtent)
        }

        // 7. 暗角
        if a.vignette > 0.001 {
            current = applyVignette(current, amount: a.vignette)
        }

        return current.cropped(to: baseExtent)
    }

    // MARK: - Stage 4: Filter Preset (3D LUT + finishing effects + intensity / glow / exposure)

    private func applyFilter(
        preset: FilterPreset,
        intensity: Double,
        extraGlow: Double,
        extraExposure: Double,
        to image: CIImage,
        baseExtent: CGRect
    ) -> CIImage {
        let clampedIntensity = min(1.0, max(0.0, intensity))
        var result = image

        if !preset.isOriginal, clampedIntensity > 0.001 {
            let cubeData = cubeGenerator.cubeData(for: preset)
            let dim = cubeGenerator.filterCubeDimension

            if var graded = CIFilter(name: "CIColorCubeWithColorSpace", parameters: [
                kCIInputImageKey: image,
                "inputCubeDimension": dim,
                "inputCubeData": cubeData,
                "inputColorSpace": workingColorSpace
            ])?.outputImage?.cropped(to: baseExtent) {
                let recipe = preset.recipe

                if recipe.glow > 0.001 {
                    let radius = max(3.0, min(baseExtent.width, baseExtent.height) * 0.018)
                    let bloom = graded
                        .clampedToExtent()
                        .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
                        .cropped(to: baseExtent)
                    let screen = bloom.applyingFilter("CIScreenBlendMode", parameters: [
                        kCIInputBackgroundImageKey: graded
                    ]).cropped(to: baseExtent)
                    graded = dissolve(from: graded, to: screen, amount: Double(recipe.glow), extent: baseExtent)
                }

                if recipe.sharpen > 0.001 {
                    graded = applySharpen(graded, amount: Double(recipe.sharpen), baseExtent: baseExtent)
                }

                if recipe.grain > 0.001 {
                    graded = applyGrain(graded, amount: Double(recipe.grain), baseExtent: baseExtent)
                }

                if recipe.vignette > 0.001 {
                    graded = applyVignette(graded, amount: Double(recipe.vignette))
                }

                if clampedIntensity >= 0.999 {
                    result = graded.cropped(to: baseExtent)
                } else {
                    result = dissolve(from: image, to: graded, amount: clampedIntensity, extent: baseExtent)
                }
            }
        }

        // User-controlled filter exposure slider (-1.5 ... +1.5 EV)
        if abs(extraExposure) > 0.001 {
            result = applyExposure(result, ev: extraExposure).cropped(to: baseExtent)
        }

        // User-controlled filter glow slider (soft dreamy bloom)
        if extraGlow > 0.001 {
            let g = min(1.0, max(0.0, extraGlow))
            let radius = max(4.0, min(baseExtent.width, baseExtent.height) * (0.014 + g * 0.022))
            let bloom = result
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
                .cropped(to: baseExtent)
            let screen = bloom.applyingFilter("CIScreenBlendMode", parameters: [
                kCIInputBackgroundImageKey: result
            ]).cropped(to: baseExtent)
            result = dissolve(from: result, to: screen, amount: g * 0.62, extent: baseExtent)
        }

        return result.cropped(to: baseExtent)
    }

    // MARK: - Local Brush Retouch (手画局部去瑕 + 保护笔)

    private func applyRetouchStrokes(
        to image: CIImage,
        strokes: [NormalizedBrushStroke],
        baseExtent: CGRect
    ) -> CIImage {
        guard strokes.contains(where: { !$0.isProtect }) else { return image }
        guard let maskUI = LocalInpaintProcessor.shared.rasterizeMask(
            strokes: strokes,
            size: baseExtent.size,
            respectProtectStrokes: true
        ), let maskCI = makeCIImage(from: maskUI) else {
            return image
        }

        let minDim = max(1, min(baseExtent.width, baseExtent.height))
        let feather = max(2.0, minDim * 0.008)
        let softMask = maskCI
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: feather])
            .cropped(to: baseExtent)

        // Multi-stage gentle blemish healing: median removes tiny spots/bumps, noise reduction + soft blur evens tone
        let smoothRadius = max(2.0, minDim * 0.009)
        let healed = image
            .applyingFilter("CIMedianFilter")
            .applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": 0.045,
                "inputSharpness": 0.15
            ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: smoothRadius])
            .cropped(to: baseExtent)

        return CIFilter(name: "CIBlendWithMask", parameters: [
            kCIInputImageKey: healed,
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: softMask
        ])?.outputImage?.cropped(to: baseExtent) ?? image
    }

    // MARK: - Lens Blur (镜头模糊：主体清晰、背景圆形光斑虚化)

    private func applyLensBlur(
        to image: CIImage,
        mask subjectMask: CIImage,
        settings: LensBlurSettings,
        baseExtent: CGRect
    ) -> CIImage {
        let strength = min(1.0, max(0.0, settings.intensity))
        guard strength > 0.001 else { return image }

        let minDim = max(1, min(baseExtent.width, baseExtent.height))
        let discRadius = max(2.0, minDim * (0.008 + strength * 0.036))

        // Subtle highlight lift before disc blur creates creamy specular bokeh dots
        var backgroundSource = image
        if settings.bokehBoost > 0.001 {
            let boost = settings.bokehBoost * 0.22
            backgroundSource = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0.0, y: 0.0),
                "inputPoint1": CIVector(x: 0.25, y: 0.25),
                "inputPoint2": CIVector(x: 0.50, y: 0.50),
                "inputPoint3": CIVector(x: 0.78, y: min(0.99, 0.78 + boost)),
                "inputPoint4": CIVector(x: 1.0, y: 1.0)
            ]).cropped(to: baseExtent)
        }

        let blurredBackground = backgroundSource
            .clampedToExtent()
            .applyingFilter("CIDiscBlur", parameters: [kCIInputRadiusKey: discRadius])
            .cropped(to: baseExtent)

        let feather = max(2.0, minDim * 0.007)
        let featheredSubjectMask = subjectMask
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: feather])
            .cropped(to: baseExtent)

        // Subject stays sharp (`inputImage`), background gets optical bokeh (`inputBackgroundImage`)
        return CIFilter(name: "CIBlendWithMask", parameters: [
            kCIInputImageKey: image,
            kCIInputBackgroundImageKey: blurredBackground,
            kCIInputMaskImageKey: featheredSubjectMask
        ])?.outputImage?.cropped(to: baseExtent) ?? image
    }

    // MARK: - Stage 6 & 7: Rotate, Flip, Straighten & Crop

    private func applyGeometryTransforms(to image: CIImage, geometry: CropGeometry) -> CIImage {
        guard geometry.hasTransformOnly else { return image }
        var current = normalizeOrigin(image)
        var size = current.extent.size

        // 1. Flip around center
        if geometry.flipHorizontal || geometry.flipVertical {
            let sx: CGFloat = geometry.flipHorizontal ? -1.0 : 1.0
            let sy: CGFloat = geometry.flipVertical ? -1.0 : 1.0
            let transform = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
                .scaledBy(x: sx, y: sy)
                .translatedBy(x: -size.width / 2, y: -size.height / 2)
            current = normalizeOrigin(current.transformed(by: transform))
        }

        // 2. Clockwise 90° rotations (in UIKit coordinates; Core Image Y points up so CW = negative radians)
        let turns = ((geometry.quarterTurns % 4) + 4) % 4
        if turns > 0 {
            let angle = -CGFloat(turns) * (.pi / 2.0)
            current = normalizeOrigin(current.transformed(by: CGAffineTransform(rotationAngle: angle)))
            size = current.extent.size
        }

        // 3. Straighten (-45° ... +45°) with exact inscribed-rectangle auto-zoom
        if abs(geometry.straightenDegrees) >= 0.01, size.width > 0, size.height > 0 {
            let radians = -CGFloat(geometry.straightenDegrees) * (.pi / 180.0)
            let absSin = abs(sin(radians))
            let absCos = abs(cos(radians))
            let scaleX = absCos + (size.height / size.width) * absSin
            let scaleY = absCos + (size.width / size.height) * absSin
            let autoScale = max(scaleX, scaleY)

            let transform = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
                .rotated(by: radians)
                .scaledBy(x: autoScale, y: autoScale)
                .translatedBy(x: -size.width / 2, y: -size.height / 2)

            current = current.transformed(by: transform).cropped(to: CGRect(origin: .zero, size: size))
            current = normalizeOrigin(current)
        }

        return current
    }

    private func applyCropRect(to image: CIImage, normalizedRect: CGRect) -> CIImage {
        let current = normalizeOrigin(image)
        let size = current.extent.size
        guard size.width > 0, size.height > 0 else { return current }

        let clamped = normalizedRect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard clamped.width > 0.02, clamped.height > 0.02 else { return current }

        // Convert UIKit top-left normalized rect to Core Image bottom-left pixel rect
        let pixelRect = CGRect(
            x: (clamped.origin.x * size.width).rounded(),
            y: ((1.0 - clamped.origin.y - clamped.height) * size.height).rounded(),
            width: max(1, (clamped.width * size.width).rounded()),
            height: max(1, (clamped.height * size.height).rounded())
        ).intersection(CGRect(origin: .zero, size: size))

        guard !pixelRect.isEmpty else { return current }
        return normalizeOrigin(current.cropped(to: pixelRect))
    }

    // MARK: - Atomic Core Image Helpers

    private func applyExposure(_ image: CIImage, ev: Double) -> CIImage {
        image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": ev])
    }

    private func applyColorControls(_ image: CIImage, saturation: Double, contrast: Double) -> CIImage {
        image.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: saturation,
            kCIInputContrastKey: contrast
        ])
    }

    private func applySharpen(_ image: CIImage, amount: Double, baseExtent: CGRect) -> CIImage {
        let radius = max(1.0, min(baseExtent.width, baseExtent.height) * 0.0022)
        return image.applyingFilter("CISharpenLuminance", parameters: [
            kCIInputSharpnessKey: amount * 1.15,
            kCIInputRadiusKey: radius
        ]).cropped(to: baseExtent)
    }

    private func applyVignette(_ image: CIImage, amount: Double) -> CIImage {
        image.applyingFilter("CIVignette", parameters: [
            kCIInputIntensityKey: amount * 1.65,
            kCIInputRadiusKey: 1.55
        ])
    }

    private func applyGrain(_ image: CIImage, amount: Double, baseExtent: CGRect) -> CIImage {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return image }
        // Convert random RGB noise into subtle neutral luminance grain
        let monochromeNoise = noise
            .cropped(to: baseExtent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                "inputGVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                "inputBVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(amount * 0.28))
            ])
            .cropped(to: baseExtent)

        // Slight scale up gives natural filmic grain size on high-res photos
        let grainScale = max(1.0, min(baseExtent.width, baseExtent.height) / 1400.0)
        let scaledNoise = monochromeNoise
            .transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))
            .cropped(to: baseExtent)

        return scaledNoise.applyingFilter("CISoftLightBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: baseExtent)
    }

    private func dissolve(from start: CIImage, to end: CIImage, amount: Double, extent: CGRect) -> CIImage {
        CIFilter(name: "CIDissolveTransition", parameters: [
            kCIInputImageKey: start,
            kCIInputTargetImageKey: end,
            kCIInputTimeKey: min(1.0, max(0.0, amount))
        ])?.outputImage?.cropped(to: extent) ?? end
    }

    private func normalizeOrigin(_ image: CIImage) -> CIImage {
        let origin = image.extent.origin
        if origin == .zero { return image }
        return image.transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
    }

    private func makeCIImage(from image: UIImage) -> CIImage? {
        if let cgImage = image.cgImage {
            return CIImage(cgImage: cgImage, options: [.colorSpace: workingColorSpace])
        }
        return CIImage(image: image, options: [.colorSpace: workingColorSpace])
    }

    private func renderToUIImage(_ ciImage: CIImage) -> UIImage? {
        let extent = ciImage.extent.integral
        guard !extent.isEmpty, let cgImage = context.createCGImage(ciImage, from: extent, format: .RGBA8, colorSpace: workingColorSpace) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }
}
