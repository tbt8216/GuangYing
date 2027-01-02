import CoreGraphics
import UIKit
import Vision

/// Normalized top-left UIKit coordinates ([0, 1] x [0, 1]) for a detected face.
struct DetectedFaceGeometry {
    let boundingBox: CGRect
    let center: CGPoint
    let leftCheek: CGPoint
    let rightCheek: CGPoint
    let chinTip: CGPoint
    let width: CGFloat
    let height: CGFloat
}

/// Normalized top-left UIKit coordinates ([0, 1] x [0, 1]) for detected human body landmarks.
struct DetectedBodyGeometry {
    let shoulderCenter: CGPoint?
    let leftShoulder: CGPoint?
    let rightShoulder: CGPoint?
    let leftElbow: CGPoint?
    let rightElbow: CGPoint?
    let leftWrist: CGPoint?
    let rightWrist: CGPoint?
    let hipCenter: CGPoint?
    let leftHip: CGPoint?
    let rightHip: CGPoint?
    let leftKnee: CGPoint?
    let rightKnee: CGPoint?
    let leftAnkle: CGPoint?
    let rightAnkle: CGPoint?
    let torsoWidth: CGFloat
}

struct PortraitLandmarks {
    var faces: [DetectedFaceGeometry] = []
    var bodies: [DetectedBodyGeometry] = []

    var hasFace: Bool { !faces.isEmpty }
    var hasBody: Bool { !bodies.isEmpty }
}

/// Runs Apple Vision face landmarks and human body pose detection completely on-device (iOS 16+).
final class BodyAndFaceDetectionService {
    static let shared = BodyAndFaceDetectionService()

    private init() {}

    func detectLandmarks(in image: UIImage) async -> PortraitLandmarks {
        guard let cgImage = image.cgImage else { return PortraitLandmarks() }

        return await Task.detached(priority: .userInitiated) {
            var result = PortraitLandmarks()
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])

            let faceRequest = VNDetectFaceLandmarksRequest()
            let bodyRequest = VNDetectHumanBodyPoseRequest()

            do {
                try handler.perform([faceRequest, bodyRequest])
            } catch {
                // Retry independently in case one request fails on unusual aspect ratios
                try? handler.perform([faceRequest])
                try? handler.perform([bodyRequest])
            }

            if let faceObservations = faceRequest.results {
                result.faces = faceObservations.map { Self.convertFace($0) }
            }
            if let bodyObservations = bodyRequest.results {
                result.bodies = bodyObservations.compactMap { Self.convertBody($0) }
            }
            return result
        }.value
    }

    // MARK: - Coordinate Conversion (Vision bottom-left -> UIKit top-left)

    private static func convertFace(_ observation: VNFaceObservation) -> DetectedFaceGeometry {
        let b = observation.boundingBox
        // Top-left normalized bounding box
        let box = CGRect(
            x: b.origin.x,
            y: 1.0 - b.origin.y - b.size.height,
            width: b.size.width,
            height: b.size.height
        )
        let center = CGPoint(x: box.midX, y: box.midY)

        // Default cheek / chin estimates from bounding box
        var leftCheek = CGPoint(x: box.minX + box.width * 0.14, y: box.minY + box.height * 0.62)
        var rightCheek = CGPoint(x: box.maxX - box.width * 0.14, y: box.minY + box.height * 0.62)
        var chinTip = CGPoint(x: box.midX, y: box.maxY - box.height * 0.04)

        if let contour = observation.landmarks?.faceContour {
            let pts = contour.normalizedPoints.map { pt in
                CGPoint(
                    x: b.origin.x + pt.x * b.size.width,
                    y: 1.0 - (b.origin.y + pt.y * b.size.height)
                )
            }
            if pts.count >= 11 {
                let leftIdx = max(0, Int(Double(pts.count - 1) * 0.24))
                let midIdx = pts.count / 2
                let rightIdx = min(pts.count - 1, Int(Double(pts.count - 1) * 0.76))
                var c1 = pts[leftIdx]
                var c2 = pts[rightIdx]
                // Vision's faceContour winds from viewer-right to viewer-left;
                // always guarantee leftCheek.x <= rightCheek.x in image display space.
                if c1.x > c2.x {
                    swap(&c1, &c2)
                }
                leftCheek = c1
                chinTip = pts[midIdx]
                rightCheek = c2
            }
        }

        if leftCheek.x > rightCheek.x {
            swap(&leftCheek, &rightCheek)
        }

        return DetectedFaceGeometry(
            boundingBox: box,
            center: center,
            leftCheek: leftCheek,
            rightCheek: rightCheek,
            chinTip: chinTip,
            width: box.width,
            height: box.height
        )
    }

    private static func convertBody(_ observation: VNHumanBodyPoseObservation) -> DetectedBodyGeometry? {
        func pt(_ joint: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let p = try? observation.recognizedPoint(joint), p.confidence > 0.25 else {
                return nil
            }
            return CGPoint(x: p.location.x, y: 1.0 - p.location.y)
        }

        let lShoulder = pt(.leftShoulder)
        let rShoulder = pt(.rightShoulder)
        let lHip = pt(.leftHip)
        let rHip = pt(.rightHip)

        let shoulderCenter: CGPoint? = {
            if let l = lShoulder, let r = rShoulder {
                return CGPoint(x: (l.x + r.x) * 0.5, y: (l.y + r.y) * 0.5)
            }
            return pt(.neck)
        }()

        let hipCenter: CGPoint? = {
            if let l = lHip, let r = rHip {
                return CGPoint(x: (l.x + r.x) * 0.5, y: (l.y + r.y) * 0.5)
            }
            return pt(.root)
        }()

        let shoulderDist: CGFloat = {
            if let l = lShoulder, let r = rShoulder {
                return hypot(r.x - l.x, r.y - l.y)
            }
            return 0
        }()

        let hipDist: CGFloat = {
            if let l = lHip, let r = rHip {
                return hypot(r.x - l.x, r.y - l.y)
            }
            return 0
        }()

        let torsoWidth = max(0.08, max(shoulderDist, hipDist * 1.15))

        return DetectedBodyGeometry(
            shoulderCenter: shoulderCenter,
            leftShoulder: lShoulder,
            rightShoulder: rShoulder,
            leftElbow: pt(.leftElbow),
            rightElbow: pt(.rightElbow),
            leftWrist: pt(.leftWrist),
            rightWrist: pt(.rightWrist),
            hipCenter: hipCenter,
            leftHip: lHip,
            rightHip: rHip,
            leftKnee: pt(.leftKnee),
            rightKnee: pt(.rightKnee),
            leftAnkle: pt(.leftAnkle),
            rightAnkle: pt(.rightAnkle),
            torsoWidth: torsoWidth
        )
    }
}
