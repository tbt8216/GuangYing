import SwiftUI
import UIKit

struct BatchPhotoItem: Identifiable {
    let id = UUID()
    let originalImage: UIImage
    let previewImage: UIImage
    var renderedPreview: UIImage?
    var isIncluded: Bool = true
}

@MainActor
final class BatchEditorViewModel: ObservableObject {
    @Published var items: [BatchPhotoItem]
    @Published var activeFilterCategory: FilterCategory = .film
    @Published var selectedFilterID: String = FilterPreset.filmPresets.first?.id ?? FilterPreset.originalID
    @Published var filterIntensity: Double = 0.85
    @Published var filterThumbnails: [String: UIImage] = [:]

    @Published var preserveOriginalSize: Bool = true
    @Published var exportFormat: ExportFormat = .jpeg
    @Published var isExporting: Bool = false
    @Published var exportedCount: Int = 0
    @Published var totalExportCount: Int = 0
    @Published var completionMessage: String?
    @Published var showCompletionAlert: Bool = false
    @Published var showPermissionAlert: Bool = false

    private let processor = ImageProcessor.shared
    private let thumbnailService = FilterThumbnailService.shared
    private let exportService = PhotoExportService.shared

    private var previewTask: Task<Void, Never>?
    private var thumbnailTask: Task<Void, Never>?

    var includedCount: Int {
        items.filter(\.isIncluded).count
    }

    var selectedPreset: FilterPreset {
        FilterPreset.preset(withID: selectedFilterID)
    }

    init(images: [UIImage]) {
        self.items = images.map { raw in
            let normalized = ImageProcessor.normalizeOrientation(raw)
            let preview = ImageProcessor.downscaledImage(normalized, maxDimension: 520)
            return BatchPhotoItem(originalImage: normalized, previewImage: preview, renderedPreview: preview)
        }
        generateFilterThumbnails()
        schedulePreviewUpdate()
    }

    deinit {
        previewTask?.cancel()
        thumbnailTask?.cancel()
    }

    func selectFilter(_ preset: FilterPreset) {
        guard selectedFilterID != preset.id else { return }
        selectedFilterID = preset.id
        if let category = preset.category {
            activeFilterCategory = category
        }
        AppTheme.hapticSelection()
        schedulePreviewUpdate()
    }

    func setIntensity(_ value: Double) {
        filterIntensity = min(1.0, max(0.0, value))
        schedulePreviewUpdate()
    }

    func toggleInclude(for itemID: UUID) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].isIncluded.toggle()
        AppTheme.hapticSelection()
    }

    func removeItem(_ itemID: UUID) {
        items.removeAll { $0.id == itemID }
        AppTheme.hapticLight()
    }

    func exportAll() {
        let targets = items.filter(\.isIncluded)
        guard !targets.isEmpty, !isExporting else { return }

        isExporting = true
        exportedCount = 0
        totalExportCount = targets.count

        let preset = selectedPreset
        let intensity = filterIntensity
        let options = ExportOptions(
            preserveOriginalSize: preserveOriginalSize,
            maxDimensionWhenScaled: 2048,
            format: exportFormat,
            jpegQuality: 0.94
        )
        let processor = self.processor
        let exporter = self.exportService

        Task {
            let permitted = await exporter.ensureAddPermission()
            guard permitted else {
                self.isExporting = false
                self.showPermissionAlert = true
                AppTheme.hapticError()
                return
            }

            var saved = 0
            var failed = 0

            for item in targets {
                let output = await Task.detached(priority: .userInitiated) {
                    processor.renderFilterOnly(
                        baseImage: item.originalImage,
                        preset: preset,
                        intensity: intensity
                    )
                }.value

                if let image = output {
                    do {
                        try await exporter.saveImage(image, options: options)
                        saved += 1
                    } catch {
                        failed += 1
                    }
                } else {
                    failed += 1
                }
                self.exportedCount += 1
            }

            self.isExporting = false
            if failed == 0 {
                AppTheme.hapticSuccess()
                self.completionMessage = "已成功将 \(saved) 张照片保存到相册（\(preset.name)）。"
            } else {
                AppTheme.hapticError()
                self.completionMessage = "已完成：成功 \(saved) 张，失败 \(failed) 张。"
            }
            self.showCompletionAlert = true
        }
    }

    private func schedulePreviewUpdate() {
        previewTask?.cancel()
        let preset = selectedPreset
        let intensity = filterIntensity
        let snapshot = items.map { ($0.id, $0.previewImage) }
        let processor = self.processor

        previewTask = Task {
            let updated: [(UUID, UIImage)] = await Task.detached(priority: .userInitiated) {
                snapshot.compactMap { id, preview in
                    guard !Task.isCancelled else { return nil }
                    let rendered = processor.renderFilterOnly(baseImage: preview, preset: preset, intensity: intensity) ?? preview
                    return (id, rendered)
                }
            }.value

            guard !Task.isCancelled else { return }
            let lookup = Dictionary(uniqueKeysWithValues: updated)
            for idx in items.indices {
                if let rendered = lookup[items[idx].id] {
                    items[idx].renderedPreview = rendered
                }
            }
        }
    }

    private func generateFilterThumbnails() {
        guard let seed = items.first?.previewImage else { return }
        thumbnailTask?.cancel()
        let service = thumbnailService
        thumbnailTask = Task {
            let map = await service.generateThumbnails(for: seed, presets: FilterPreset.allPresets)
            guard !Task.isCancelled else { return }
            self.filterThumbnails = map
        }
    }
}
