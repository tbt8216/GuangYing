import CoreImage
import UIKit
import Vision

enum SubjectMaskMethod: String {
    case foregroundInstance = "AI 智能主体识别"
    case personSegmentation = "人像主体识别"
    case saliencyFallback = "画面焦点识别"

    var detailHint: String {
        switch self {
        case .foregroundInstance:
            return "已使用高精度主体分割生成蒙版"
        case .personSegmentation:
            return "已识别人像主体（iOS 16 兼容模式）"
        case .saliencyFallback:
            return "未检测到人像，已基于视觉焦点生成软蒙版"
        }
    }
}

struct SubjectMaskResult {
    let maskImage: UIImage
    let method: SubjectMaskMethod
}

enum SubjectMaskError: LocalizedError {
    case invalidImage
    case noSubjectFound

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "无法读取图片数据"
        case .noSubjectFound:
            return "未能识别到清晰主体，请换一张主体更突出的照片重试"
        }
    }
}

/// Generates a grayscale subject mask using Apple Vision:
/// - iOS 17.0+: `VNGenerateForegroundInstanceMaskRequest` (people, pets, products, objects)
/// - iOS 16.0+: `VNGeneratePersonSegmentationRequest`, falling back to `VNGenerateAttentionBasedSaliencyImageRequest`
final class SubjectMaskService {
    static let shared = SubjectMaskService()

    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private init() {}

    func generateSubjectMask(for image: UIImage) async throws -> SubjectMaskResult {
        guard let cgImage = image.cgImage else {
            throw SubjectMaskError.invalidImage
        }

        return try await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { throw SubjectMaskError.noSubjectFound }
            let targetSize = CGSize(width: cgImage.width, height: cgImage.height)

            // Primary path: iOS 17+ Foreground Instance Mask
            if #available(iOS 17.0, *) {
                if let mask = try? self.generateForegroundInstanceMask(cgImage: cgImage, targetSize: targetSize) {
                    return SubjectMaskResult(maskImage: mask, method: .foregroundInstance)
                }
            }

            // Secondary path: iOS 16+ Person Segmentation
            if let personMask = try? self.generatePersonMask(cgImage: cgImage, targetSize: targetSize) {
                return SubjectMaskResult(maskImage: personMask, method: .personSegmentation)
            }

            // Fallback path: Attention-based Saliency Map (works on landscapes, food, pets on iOS 16)
            if let saliencyMask = try? self.generateSaliencyMask(cgImage: cgImage, targetSize: targetSize) {
                return SubjectMaskResult(maskImage: saliencyMask, method: .saliencyFallback)
            }

            throw SubjectMaskError.noSubjectFound
        }.value
    }

    // MARK: - iOS 17+ Foreground Instance Mask

    @available(iOS 17.0, *)
    private func generateForegroundInstanceMask(cgImage: CGImage, targetSize: CGSize) throws -> UIImage? {
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])

        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            return nil
        }

        let buffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler)
        return renderMaskBuffer(buffer, targetSize: targetSize)
    }

    // MARK: - iOS 16+ Person Segmentation

    private func generatePersonMask(cgImage: CGImage, targetSize: CGSize) throws -> UIImage? {
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try handler.perform([request])

        guard let observation = request.results?.first else { return nil }
        let buffer = observation.pixelBuffer

        // Verify the mask actually covers a meaningful portion of the image (at least 1.5%)
        guard pixelCoverage(of: buffer) > 0.015 else {
            return nil
        }
        return renderMaskBuffer(buffer, targetSize: targetSize)
    }

    // MARK: - iOS 16+ Attention Saliency Fallback

    private func generateSaliencyMask(cgImage: CGImage, targetSize: CGSize) throws -> UIImage? {
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        try handler.perform([request])

        guard let observation = request.results?.first else { return nil }
        let ciMask = CIImage(cvPixelBuffer: observation.pixelBuffer)
        let extent = ciMask.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        // Enhance contrast slightly so salient subject stands out cleanly from background
        let stretched = ciMask
            .applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 2.2,
                kCIInputBrightnessKey: -0.05
            ])
            .transformed(by: CGAffineTransform(scaleX: targetSize.width / extent.width, y: targetSize.height / extent.height))
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(8.0, min(targetSize.width, targetSize.height) * 0.02)])
            .cropped(to: CGRect(origin: .zero, size: targetSize))

        guard let maskCG = ciContext.createCGImage(stretched, from: CGRect(origin: .zero, size: targetSize)) else {
            return nil
        }
        return UIImage(cgImage: maskCG, scale: 1.0, orientation: .up)
    }

    // MARK: - Helpers

    private func renderMaskBuffer(_ pixelBuffer: CVPixelBuffer, targetSize: CGSize) -> UIImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let extent = ciImage.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        let scaled = ciImage
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: targetSize.width / extent.width, y: targetSize.height / extent.height))
            .cropped(to: CGRect(origin: .zero, size: targetSize))

        guard let cgImage = ciContext.createCGImage(scaled, from: CGRect(origin: .zero, size: targetSize)) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }

    private func pixelCoverage(of pixelBuffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return 0 }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard width > 0, height > 0 else { return 0 }

        var foregroundCount = 0
        var sampledCount = 0
        let step = max(1, min(width, height) / 80)

        let ptr = base.assumingMemoryBound(to: UInt8.self)
        var y = 0
        while y < height {
            var x = 0
            while x < width {
                let value = ptr[y * bytesPerRow + x]
                if value > 128 {
                    foregroundCount += 1
                }
                sampledCount += 1
                x += step
            }
            y += step
        }

        return sampledCount > 0 ? Double(foregroundCount) / Double(sampledCount) : 0
    }
}
