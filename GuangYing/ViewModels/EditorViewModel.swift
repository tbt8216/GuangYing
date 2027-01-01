import Combine
import SwiftUI
import UIKit

@MainActor
final class EditorViewModel: ObservableObject {
    // Source images
    let originalImage: UIImage
    let workingImage: UIImage

    // Rendered outputs
    @Published var previewImage: UIImage?
    @Published var filterThumbnails: [String: UIImage] = [:]

    // Editor state
    @Published var editState = EditState()
    @Published var activeTab: EditorTab = .filter
    @Published var activeFilterCategory: FilterCategory = .film
    @Published var activeAdjustment: AdjustmentParameter = .exposure
    @Published var activeMaskTarget: MaskTarget = .subject

    // Interaction flags
    @Published var isComparingOriginal = false
    @Published var showMaskOverlay = false

    // Subject mask state
    @Published var subjectMask: UIImage?
    @Published var subjectMaskMethod: SubjectMaskMethod?
    @Published var isGeneratingMask = false
    @Published var maskStatusMessage: String?

    // Undo / Redo
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    private var undoStack: [EditState] = []
    private var redoStack: [EditState] = []
    private var dragSnapshotState: EditState?

    // Export state
    @Published var showExportSheet = false
    @Published var exportOptions = ExportOptions()
    @Published var isExporting = false
    @Published var toastMessage: String?
    @Published var toastIsError = false
    @Published var showPermissionAlert = false

    private let processor = ImageProcessor.shared
    private let maskService = SubjectMaskService.shared
    private let thumbnailService = FilterThumbnailService.shared
    private let exportService = PhotoExportService.shared

    private var renderTask: Task<Void, Never>?
    private var thumbnailTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    var originalPixelSize: CGSize {
        CGSize(
            width: (originalImage.size.width * originalImage.scale).rounded(),
            height: (originalImage.size.height * originalImage.scale).rounded()
        )
    }

    var transformedWorkingSize: CGSize {
        ImageProcessor.transformedCanvasSize(
            baseSize: CGSize(
                width: workingImage.size.width * workingImage.scale,
                height: workingImage.size.height * workingImage.scale
            ),
            geometry: editState.crop
        )
    }

    var currentOutputPixelSize: CGSize {
        ImageProcessor.outputPixelSize(
            originalSize: originalPixelSize,
            geometry: editState.crop,
            preserveOriginalSize: exportOptions.preserveOriginalSize,
            maxDimension: exportOptions.maxDimensionWhenScaled
        )
    }

    var displayedImage: UIImage {
        if isComparingOriginal {
            return workingImage
        }
        return previewImage ?? workingImage
    }

    init(originalImage: UIImage) {
        let normalized = ImageProcessor.normalizeOrientation(originalImage)
        self.originalImage = normalized
        self.workingImage = ImageProcessor.downscaledImage(normalized, maxDimension: 1500)
        self.previewImage = self.workingImage

        generateThumbnails()
        scheduleRender()
    }

    deinit {
        renderTask?.cancel()
        thumbnailTask?.cancel()
        toastTask?.cancel()
    }

    // MARK: - Filter Actions

    func selectFilter(_ preset: FilterPreset) {
        guard editState.selectedFilterID != preset.id else { return }
        pushUndoState(editState)
        editState.selectedFilterID = preset.id
        if let cat = preset.category {
            activeFilterCategory = cat
        }
        AppTheme.hapticSelection()
        scheduleRender()
    }

    func setFilterIntensity(_ value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.filterIntensity = min(1.0, max(0.0, value))
        }
    }

    // MARK: - Basic Adjustment Actions

    func setAdjustment(_ param: AdjustmentParameter, value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.adjustments[param] = value
        }
    }

    func resetAdjustment(_ param: AdjustmentParameter) {
        guard abs(editState.adjustments[param]) > 0.001 else { return }
        pushUndoState(editState)
        editState.adjustments[param] = 0
        AppTheme.hapticLight()
        scheduleRender()
    }

    func resetAllAdjustments() {
        guard !editState.adjustments.isDefault else { return }
        pushUndoState(editState)
        editState.adjustments = BasicAdjustments()
        AppTheme.hapticLight()
        scheduleRender()
    }

    // MARK: - Beauty Actions

    func setBeauty(_ param: BeautyParameter, value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            switch param {
            case .smoothing: state.beauty.smoothing = min(1.0, max(0.0, value))
            case .whitening: state.beauty.whitening = min(1.0, max(0.0, value))
            }
        }
    }

    func resetBeauty() {
        guard !editState.beauty.isDefault else { return }
        pushUndoState(editState)
        editState.beauty = BeautySettings()
        AppTheme.hapticLight()
        scheduleRender()
    }

    // MARK: - Crop & Geometry Actions

    func selectAspectRatio(_ ratio: CropAspectRatio) {
        pushUndoState(editState)
        editState.crop.aspectRatio = ratio
        editState.crop.normalizedRect = CropGeometry.fittedRect(for: ratio, imageSize: transformedWorkingSize)
        AppTheme.hapticSelection()
        scheduleRender()
    }

    func updateCropRect(_ rect: CGRect, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.crop.normalizedRect = rect
        }
    }

    func rotateClockwise() {
        pushUndoState(editState)
        editState.crop.quarterTurns = (editState.crop.quarterTurns + 1) % 4
        if editState.crop.aspectRatio != .free {
            editState.crop.normalizedRect = CropGeometry.fittedRect(
                for: editState.crop.aspectRatio,
                imageSize: transformedWorkingSize
            )
        }
        AppTheme.hapticLight()
        scheduleRender()
    }

    func rotateCounterClockwise() {
        pushUndoState(editState)
        editState.crop.quarterTurns = (editState.crop.quarterTurns + 3) % 4
        if editState.crop.aspectRatio != .free {
            editState.crop.normalizedRect = CropGeometry.fittedRect(
                for: editState.crop.aspectRatio,
                imageSize: transformedWorkingSize
            )
        }
        AppTheme.hapticLight()
        scheduleRender()
    }

    func toggleFlipHorizontal() {
        pushUndoState(editState)
        editState.crop.flipHorizontal.toggle()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func toggleFlipVertical() {
        pushUndoState(editState)
        editState.crop.flipVertical.toggle()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func setStraightenDegrees(_ degrees: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.crop.straightenDegrees = min(45.0, max(-45.0, degrees))
        }
    }

    func resetCrop() {
        guard !editState.crop.isDefault else { return }
        pushUndoState(editState)
        editState.crop = CropGeometry()
        AppTheme.hapticLight()
        scheduleRender()
    }

    // MARK: - Smart Subject Mask Actions

    func generateSmartSubjectMask() {
        guard !isGeneratingMask else { return }
        isGeneratingMask = true
        maskStatusMessage = "正在智能识别主体…"

        let source = workingImage
        Task {
            do {
                let result = try await maskService.generateSubjectMask(for: source)
                self.subjectMask = result.maskImage
                self.subjectMaskMethod = result.method
                self.showMaskOverlay = true
                self.maskStatusMessage = result.method.detailHint
                self.isGeneratingMask = false
                AppTheme.hapticSuccess()
                self.scheduleRender()
            } catch {
                self.isGeneratingMask = false
                self.maskStatusMessage = nil
                AppTheme.hapticError()
                self.showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func toggleMaskOverlay() {
        guard subjectMask != nil else { return }
        showMaskOverlay.toggle()
        AppTheme.hapticSelection()
        scheduleRender()
    }

    func setMaskTarget(_ target: MaskTarget) {
        guard activeMaskTarget != target else { return }
        activeMaskTarget = target
        AppTheme.hapticSelection()
        if showMaskOverlay {
            scheduleRender()
        }
    }

    func toggleInvertMask() {
        guard subjectMask != nil else { return }
        pushUndoState(editState)
        editState.mask.invertMask.toggle()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func setMaskExposure(_ value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            if self.activeMaskTarget == .subject {
                state.mask.subjectExposure = value
            } else {
                state.mask.backgroundExposure = value
            }
        }
    }

    func setMaskSaturation(_ value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            if self.activeMaskTarget == .subject {
                state.mask.subjectSaturation = value
            } else {
                state.mask.backgroundSaturation = value
            }
        }
    }

    func clearMask() {
        pushUndoState(editState)
        subjectMask = nil
        subjectMaskMethod = nil
        showMaskOverlay = false
        maskStatusMessage = nil
        editState.mask = MaskAdjustments()
        AppTheme.hapticLight()
        scheduleRender()
    }

    // MARK: - Tab Switch

    func selectTab(_ tab: EditorTab) {
        guard activeTab != tab else { return }
        let wasCrop = activeTab == .crop
        let isCrop = tab == .crop
        let wasMask = activeTab == .mask
        activeTab = tab
        AppTheme.hapticSelection()

        // Hide mask overlay automatically when leaving the mask tab
        if wasMask && showMaskOverlay {
            showMaskOverlay = false
            scheduleRender()
        } else if wasCrop != isCrop {
            scheduleRender()
        }
    }

    // MARK: - Undo / Redo / Reset All

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(editState)
        editState = previous
        updateUndoFlags()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(editState)
        editState = next
        updateUndoFlags()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func resetAllEdits() {
        guard editState.hasAnyEdits else { return }
        pushUndoState(editState)
        editState = EditState()
        showMaskOverlay = false
        AppTheme.hapticLight()
        scheduleRender()
    }

    private func handleContinuousEdit(isEditing: Bool, mutate: (inout EditState) -> Void) {
        if isEditing && dragSnapshotState == nil {
            dragSnapshotState = editState
        }
        mutate(&editState)
        if !isEditing, let snapshot = dragSnapshotState {
            if snapshot != editState {
                pushUndoState(snapshot)
            }
            dragSnapshotState = nil
        }
        scheduleRender()
    }

    private func pushUndoState(_ snapshot: EditState) {
        undoStack.append(snapshot)
        if undoStack.count > 40 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
        updateUndoFlags()
    }

    private func updateUndoFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    // MARK: - Rendering

    func scheduleRender() {
        renderTask?.cancel()
        let state = editState
        let base = workingImage
        let mask = subjectMask
        let overlay = (activeTab == .mask) && showMaskOverlay
        let target = activeMaskTarget
        let applyCrop = (activeTab != .crop)
        let processor = self.processor

        renderTask = Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                processor.render(
                    baseImage: base,
                    state: state,
                    subjectMask: mask,
                    showMaskOverlay: overlay,
                    overlayTarget: target,
                    applyCrop: applyCrop
                )
            }.value

            guard !Task.isCancelled, let rendered = rendered else { return }
            self.previewImage = rendered
        }
    }

    private func generateThumbnails() {
        thumbnailTask?.cancel()
        let source = workingImage
        let service = thumbnailService
        thumbnailTask = Task {
            let map = await service.generateThumbnails(for: source, presets: FilterPreset.allPresets)
            guard !Task.isCancelled else { return }
            self.filterThumbnails = map
        }
    }

    // MARK: - Export

    func exportToPhotoLibrary() {
        guard !isExporting else { return }
        isExporting = true

        let fullImage = originalImage
        let state = editState
        let mask = subjectMask
        let options = exportOptions
        let processor = self.processor
        let exporter = self.exportService

        Task {
            do {
                let rendered = await Task.detached(priority: .userInitiated) {
                    processor.render(
                        baseImage: fullImage,
                        state: state,
                        subjectMask: mask,
                        showMaskOverlay: false,
                        overlayTarget: .subject,
                        applyCrop: true
                    )
                }.value

                guard let finalImage = rendered else {
                    throw PhotoExportError.renderFailed
                }

                try await exporter.saveImage(finalImage, options: options)
                self.isExporting = false
                self.showExportSheet = false
                let sizeText = options.preserveOriginalSize ? "原图尺寸" : "高清尺寸"
                AppTheme.hapticSuccess()
                self.showToast("已保存到相册（\(sizeText)）", isError: false)
            } catch PhotoExportError.permissionDenied {
                self.isExporting = false
                self.showPermissionAlert = true
                AppTheme.hapticError()
            } catch {
                self.isExporting = false
                AppTheme.hapticError()
                self.showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func showToast(_ message: String, isError: Bool) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            toastMessage = message
            toastIsError = isError
        }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self.toastMessage = nil
            }
        }
    }
}
