import UIKit

/// Generates and caches small filter preview thumbnails on a background task.
final class FilterThumbnailService {
    static let shared = FilterThumbnailService()

    private let processor = ImageProcessor.shared
    private init() {}

    func generateThumbnails(
        for baseImage: UIImage,
        presets: [FilterPreset],
        thumbnailSize: CGFloat = 132
    ) async -> [String: UIImage] {
        let seed = centerCroppedSquare(from: baseImage, side: thumbnailSize)

        return await Task.detached(priority: .utility) { [weak self] in
            guard let self = self else { return [:] }
            var results: [String: UIImage] = [:]
            results[FilterPreset.originalID] = seed

            for preset in presets {
                if Task.isCancelled { break }
                if let rendered = self.processor.renderFilterOnly(baseImage: seed, preset: preset, intensity: 0.9) {
                    results[preset.id] = rendered
                }
            }
            return results
        }.value
    }

    private func centerCroppedSquare(from image: UIImage, side: CGFloat) -> UIImage {
        let width = image.size.width * image.scale
        let height = image.size.height * image.scale
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)

        return renderer.image { _ in
            guard width > 0, height > 0 else { return }
            let scale = max(side / width, side / height)
            let drawW = width * scale
            let drawH = height * scale
            let originX = (side - drawW) * 0.5
            let originY = (side - drawH) * 0.5
            image.draw(in: CGRect(x: originX, y: originY, width: drawW, height: drawH))
        }
    }
}
