import Photos
import UIKit
import UniformTypeIdentifiers

enum PhotoExportError: LocalizedError {
    case permissionDenied
    case renderFailed
    case encodingFailed
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "没有相册写入权限，请在系统设置中允许「光影」添加照片"
        case .renderFailed:
            return "图片渲染失败，请重试"
        case .encodingFailed:
            return "图片编码失败"
        case .saveFailed(let message):
            return "保存失败：\(message)"
        }
    }
}

/// Handles Photos library authorization and exact-resolution JPEG/PNG saving.
final class PhotoExportService {
    static let shared = PhotoExportService()

    private init() {}

    func ensureAddPermission() async -> Bool {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch current {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            return status == .authorized || status == .limited
        default:
            return false
        }
    }

    func saveImage(_ image: UIImage, options: ExportOptions) async throws {
        let granted = await ensureAddPermission()
        guard granted else {
            throw PhotoExportError.permissionDenied
        }

        let targetImage: UIImage
        if options.preserveOriginalSize {
            targetImage = image
        } else {
            targetImage = ImageProcessor.downscaledImage(image, maxDimension: options.maxDimensionWhenScaled)
        }

        let data: Data?
        let uti: String
        switch options.format {
        case .jpeg:
            data = targetImage.jpegData(compressionQuality: options.jpegQuality)
            uti = UTType.jpeg.identifier
        case .png:
            data = targetImage.pngData()
            uti = UTType.png.identifier
        }

        guard let encodedData = data else {
            throw PhotoExportError.encodingFailed
        }

        try await writeToPhotoLibrary(data: encodedData, uniformTypeIdentifier: uti)
    }

    private func writeToPhotoLibrary(data: Data, uniformTypeIdentifier: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                let resourceOptions = PHAssetResourceCreationOptions()
                resourceOptions.uniformTypeIdentifier = uniformTypeIdentifier
                request.addResource(with: .photo, data: data, options: resourceOptions)
            }, completionHandler: { success, error in
                if success {
                    continuation.resume(returning: ())
                } else if let error = error {
                    continuation.resume(throwing: PhotoExportError.saveFailed(error.localizedDescription))
                } else {
                    continuation.resume(throwing: PhotoExportError.saveFailed("未知错误"))
                }
            })
        }
    }
}
