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
    @Published var activeBeautySubTab: BeautySubTab = .skin
    @Published var activeFilterCategory: FilterCategory = .film
    @Published var activeAdjustment: AdjustmentParameter = .exposure
    @Published var activeMaskTarget: MaskTarget = .subject

    // Brush tool state (局部去瑕 & 本地移除)
    @Published var retouchBrushMode: RetouchBrushMode = .heal
    @Published var retouchBrushSize: Double = 0.045 // normalized fraction of min(w, h)
    @Published var removeBrushSize: Double = 0.055  // normalized fraction of min(w, h)
    @Published var activeLiveStroke: NormalizedBrushStroke?
    @Published var isProcessingInpaint = false

    // Landmark & reshape state
    @Published var detectedLandmarks: PortraitLandmarks?
    @Published var isDetectingLandmarks = false
    @Published var reshapeStatusMessage: String?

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

    // Cached local inpaint result on workingImage so subsequent slider drags remain 60fps
    private var cachedInpaintedStrokes: [NormalizedBrushStroke] = []
    private var cachedInpaintedWorkingImage: UIImage?

    // Export state
    @Published var showExportSheet = false
    @Published var exportOptions = ExportOptions()
    @Published var isExporting = false
    @Published var toastMessage: String?
    @Published var toastIsError = false
    @Published var showPermissionAlert = false

    private let processor = ImageProcessor.shared
    private let maskService = SubjectMaskService.shared
    private let landmarkService = BodyAndFaceDetectionService.shared
    private let quickEnhanceService = QuickEnhanceService.shared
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

    func setFilterGlow(_ value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.filterGlow = min(1.0, max(0.0, value))
        }
    }

    func setFilterExposure(_ value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.filterExposure = min(1.5, max(-1.5, value))
        }
    }

    // MARK: - Quick Actions (快速操作：自动曝光 / 白平衡 / 去雾 / 轻度美颜)

    func applyQuickAction(_ action: QuickActionType) {
        let source = workingImage
        switch action {
        case .lightBeauty:
            pushUndoState(editState)
            editState.beauty.smoothing = max(editState.beauty.smoothing, 0.28)
            editState.beauty.whitening = max(editState.beauty.whitening, 0.22)
            AppTheme.hapticSuccess()
            showToast("已应用轻度美颜（可撤销）", isError: false)
            scheduleRender()

        case .autoExposure:
            Task {
                let adj = await Task.detached(priority: .userInitiated) { [quickEnhanceService] in
                    quickEnhanceService.computeAutoExposure(for: source)
                }.value
                guard let adj = adj else { return }
                self.pushUndoState(self.editState)
                self.editState.adjustments.exposure = adj.exposure
                self.editState.adjustments.highlights = adj.highlights
                self.editState.adjustments.shadows = adj.shadows
                self.editState.adjustments.contrast = max(self.editState.adjustments.contrast, adj.contrast)
                AppTheme.hapticSuccess()
                self.showToast("已应用自动曝光（可撤销）", isError: false)
                self.scheduleRender()
            }

        case .autoWhiteBalance:
            Task {
                let wb = await Task.detached(priority: .userInitiated) { [quickEnhanceService] in
                    quickEnhanceService.computeAutoWhiteBalance(for: source)
                }.value
                guard let wb = wb else { return }
                self.pushUndoState(self.editState)
                self.editState.adjustments.temperature = wb.temperature
                self.editState.adjustments.tint = wb.tint
                AppTheme.hapticSuccess()
                self.showToast("已应用自动白平衡（可撤销）", isError: false)
                self.scheduleRender()
            }

        case .autoDehaze:
            Task {
                let adj = await Task.detached(priority: .userInitiated) { [quickEnhanceService] in
                    quickEnhanceService.computeAutoDehaze(for: source)
                }.value
                guard let adj = adj else { return }
                self.pushUndoState(self.editState)
                self.editState.adjustments.contrast = adj.contrast
                self.editState.adjustments.shadows = adj.shadows
                self.editState.adjustments.highlights = adj.highlights
                self.editState.adjustments.saturation = adj.saturation
                self.editState.adjustments.sharpen = adj.sharpen
                AppTheme.hapticSuccess()
                self.showToast("已应用一键去雾（可撤销）", isError: false)
                self.scheduleRender()
            }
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

    // MARK: - Portrait Slim / Face Reshape / Body Shape Actions

    func ensureLandmarksAndMaskIfNeeded(forceBackgroundMask: Bool = false) {
        if detectedLandmarks == nil && !isDetectingLandmarks {
            isDetectingLandmarks = true
            reshapeStatusMessage = "正在识别人脸与人体轮廓…"
            let source = workingImage
            Task {
                let result = await self.landmarkService.detectLandmarks(in: source)
                self.detectedLandmarks = result
                self.isDetectingLandmarks = false
                if result.hasFace && result.hasBody {
                    self.reshapeStatusMessage = "已识别人脸与全身关键点"
                } else if result.hasFace {
                    self.reshapeStatusMessage = "已识别人脸（未检测到全身）"
                } else if result.hasBody {
                    self.reshapeStatusMessage = "已识别人体关键点（未检测到人脸）"
                } else {
                    self.reshapeStatusMessage = "未检测到清晰人脸或人体"
                }
                if self.editState.reshape.hasAnyWarp {
                    self.scheduleRender()
                }
            }
        }

        if (forceBackgroundMask || editState.reshape.protectBackground) && subjectMask == nil && !isGeneratingMask {
            generateSmartSubjectMask(showOverlayAfter: false, silent: true)
        }
    }

    func setReshapeValue(_ keyPath: WritableKeyPath<ReshapeSettings, Double>, value: Double, isEditing: Bool) {
        if detectedLandmarks == nil {
            ensureLandmarksAndMaskIfNeeded()
        } else if editState.reshape.protectBackground && subjectMask == nil && !isGeneratingMask {
            generateSmartSubjectMask(showOverlayAfter: false, silent: true)
        }
        handleContinuousEdit(isEditing: isEditing) { state in
            state.reshape[keyPath: keyPath] = value
        }
    }

    func toggleProtectBackground() {
        pushUndoState(editState)
        editState.reshape.protectBackground.toggle()
        AppTheme.hapticSelection()
        if editState.reshape.protectBackground && subjectMask == nil {
            generateSmartSubjectMask(showOverlayAfter: false, silent: true)
        } else {
            scheduleRender()
        }
    }

    func resetReshape() {
        guard editState.reshape.hasAnyWarp else { return }
        pushUndoState(editState)
        editState.reshape.resetWarpValues()
        AppTheme.hapticLight()
        showToast("已还原瘦脸瘦身变形", isError: false)
        scheduleRender()
    }

    // MARK: - Local Brush Retouch (手画局部去瑕)

    func commitRetouchStroke(_ stroke: NormalizedBrushStroke) {
        guard !stroke.points.isEmpty else { return }
        pushUndoState(editState)
        editState.retouchStrokes.append(stroke)
        activeLiveStroke = nil
        AppTheme.hapticLight()
        scheduleRender()
    }

    func undoLastRetouchStroke() {
        guard !editState.retouchStrokes.isEmpty else { return }
        pushUndoState(editState)
        editState.retouchStrokes.removeLast()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func resetRetouchStrokes() {
        guard !editState.retouchStrokes.isEmpty else { return }
        pushUndoState(editState)
        editState.retouchStrokes.removeAll()
        AppTheme.hapticLight()
        scheduleRender()
    }

    // MARK: - Local Object Removal (本地移除)

    func commitRemovalStroke(_ stroke: NormalizedBrushStroke) {
        guard !stroke.points.isEmpty else { return }
        pushUndoState(editState)
        editState.removalStrokes.append(stroke)
        activeLiveStroke = nil
        AppTheme.hapticLight()
        scheduleRender()
    }

    func undoLastRemovalStroke() {
        guard !editState.removalStrokes.isEmpty else { return }
        pushUndoState(editState)
        editState.removalStrokes.removeLast()
        AppTheme.hapticLight()
        scheduleRender()
    }

    func resetRemovalStrokes() {
        guard !editState.removalStrokes.isEmpty else { return }
        pushUndoState(editState)
        editState.removalStrokes.removeAll()
        cachedInpaintedStrokes = []
        cachedInpaintedWorkingImage = nil
        AppTheme.hapticLight()
        scheduleRender()
    }

    // MARK: - Lens Blur (镜头模糊)

    func setLensBlurIntensity(_ value: Double, isEditing: Bool) {
        if subjectMask == nil && !isGeneratingMask && value > 0.01 {
            generateSmartSubjectMask(showOverlayAfter: false, silent: true)
        }
        handleContinuousEdit(isEditing: isEditing) { state in
            state.lensBlur.intensity = min(1.0, max(0.0, value))
        }
    }

    func setLensBlurBokeh(_ value: Double, isEditing: Bool) {
        handleContinuousEdit(isEditing: isEditing) { state in
            state.lensBlur.bokehBoost = min(1.0, max(0.0, value))
        }
    }

    func resetLensBlur() {
        guard !editState.lensBlur.isDefault else { return }
        pushUndoState(editState)
        editState.lensBlur = LensBlurSettings()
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

    func generateSmartSubjectMask(showOverlayAfter: Bool = true, silent: Bool = false) {
        guard !isGeneratingMask else { return }
        isGeneratingMask = true
        if !silent {
            maskStatusMessage = "正在智能识别主体…"
        }

        let source = workingImage
        Task {
            do {
                let result = try await maskService.generateSubjectMask(for: source)
                self.subjectMask = result.maskImage
                self.subjectMaskMethod = result.method
                if showOverlayAfter {
                    self.showMaskOverlay = true
                }
                self.maskStatusMessage = result.method.detailHint
                self.isGeneratingMask = false
                if !silent {
                    AppTheme.hapticSuccess()
                }
                self.scheduleRender()
            } catch {
                self.isGeneratingMask = false
                if !silent {
                    self.maskStatusMessage = nil
                    AppTheme.hapticError()
                    self.showToast(error.localizedDescription, isError: true)
                }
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
        activeLiveStroke = nil
        AppTheme.hapticSelection()

        if tab == .lensBlur && subjectMask == nil && !isGeneratingMask {
            generateSmartSubjectMask(showOverlayAfter: false, silent: true)
        } else if tab == .beauty && (activeBeautySubTab == .slim || activeBeautySubTab == .faceReshape || activeBeautySubTab == .bodyShape) {
            ensureLandmarksAndMaskIfNeeded()
        }

        // Hide mask overlay automatically when leaving the mask tab
        if wasMask && showMaskOverlay {
            showMaskOverlay = false
            scheduleRender()
        } else if wasCrop != isCrop {
            scheduleRender()
        }
    }

    func selectBeautySubTab(_ subTab: BeautySubTab) {
        guard activeBeautySubTab != subTab else { return }
        activeBeautySubTab = subTab
        activeLiveStroke = nil
        AppTheme.hapticSelection()
        if subTab == .slim || subTab == .faceReshape || subTab == .bodyShape {
            ensureLandmarksAndMaskIfNeeded()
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
        activeLiveStroke = nil
        cachedInpaintedStrokes = []
        cachedInpaintedWorkingImage = nil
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
        let rawWorking = workingImage
        let mask = subjectMask
        let lm = detectedLandmarks
        let overlay = (activeTab == .mask) && showMaskOverlay
        let target = activeMaskTarget
        let applyCrop = (activeTab != .crop)
        let processor = self.processor

        // Reuse cached inpainted working image when removalStrokes haven't changed
        let needsInpaintCompute = !state.removalStrokes.isEmpty && state.removalStrokes != cachedInpaintedStrokes
        let preInpainted: UIImage? = (!state.removalStrokes.isEmpty && !needsInpaintCompute) ? cachedInpaintedWorkingImage : nil
        let targetStrokes = state.removalStrokes

        if needsInpaintCompute {
            isProcessingInpaint = true
        }

        renderTask = Task {
            let result: (UIImage?, UIImage?) = await Task.detached(priority: .userInitiated) {
                var baseToUse = rawWorking
                var newlyInpainted: UIImage? = nil

                if !targetStrokes.isEmpty {
                    if let cached = preInpainted {
                        baseToUse = cached
                    } else if let filled = LocalInpaintProcessor.shared.inpaint(image: rawWorking, strokes: targetStrokes) {
                        baseToUse = filled
                        newlyInpainted = filled
                    }
                    // Already applied to baseToUse; prevent double-inpainting inside render()
                    var renderState = state
                    renderState.removalStrokes = []
                    let out = processor.render(
                        baseImage: baseToUse,
                        state: renderState,
                        subjectMask: mask,
                        landmarks: lm,
                        showMaskOverlay: overlay,
                        overlayTarget: target,
                        applyCrop: applyCrop
                    )
                    return (out, newlyInpainted)
                }

                let out = processor.render(
                    baseImage: baseToUse,
                    state: state,
                    subjectMask: mask,
                    landmarks: lm,
                    showMaskOverlay: overlay,
                    overlayTarget: target,
                    applyCrop: applyCrop
                )
                return (out, nil)
            }.value

            guard !Task.isCancelled else { return }
            if let newlyInpainted = result.1 {
                self.cachedInpaintedStrokes = targetStrokes
                self.cachedInpaintedWorkingImage = newlyInpainted
            } else if targetStrokes.isEmpty {
                self.cachedInpaintedStrokes = []
                self.cachedInpaintedWorkingImage = nil
            }
            self.isProcessingInpaint = false
            if let rendered = result.0 {
                self.previewImage = rendered
            }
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
        let lm = detectedLandmarks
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
                        landmarks: lm,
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
