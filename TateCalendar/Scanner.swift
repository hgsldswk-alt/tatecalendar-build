import SwiftUI
import Vision
import VisionKit
import CoreImage
import CoreImage.CIFilterBuiltins
import TateKit

enum Scanner {
    enum Problem: Error { case badImage }

    static func read(_ image: UIImage, flatten: Bool, today: Day) async throws -> ScanResult? {
        guard var cg = upright(image) else { throw Problem.badImage }
        return try await Task.detached(priority: .userInitiated) {
            if flatten, let straight = straighten(cg) { cg = straight }
            let obs = try recognize(cg, correct: true)
            let part = 0.24, zoom = 3.0
            var column: [ScanText] = []
            let stripWidth = Int(Double(cg.width) * part)
            if let strip = cg.cropping(to: CGRect(x: 0, y: 0, width: stripWidth, height: cg.height)),
               let big = scaled(strip, zoom) {
                column = try recognize(big, correct: false).map { t in
                    var q = t.q
                    for i in stride(from: 0, to: 8, by: 2) { q[i] = q[i] * Double(stripWidth) / Double(cg.width) }
                    return ScanText(t: t.t, q: q, c: t.c)
                }
            }
            let page = ScanPage(w: Double(cg.width), h: Double(cg.height), obs: obs, col: column)
            return ScheduleParser.parse(page, defaultYear: today.year)
        }.value
    }

    private static func upright(_ image: UIImage) -> CGImage? {
        let long = max(image.size.width, image.size.height) * image.scale
        let ratio = min(1, 2600 / max(1, long))
        let size = CGSize(width: image.size.width * image.scale * ratio, height: image.size.height * image.scale * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }

    private static func straighten(_ image: CGImage) -> CGImage? {
        let request = VNDetectDocumentSegmentationRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        guard let d = request.results?.first, d.confidence > 0.6 else { return nil }
        let source = CIImage(cgImage: image)
        let w = source.extent.width, h = source.extent.height
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = source
        filter.topLeft = CGPoint(x: d.topLeft.x * w, y: d.topLeft.y * h)
        filter.topRight = CGPoint(x: d.topRight.x * w, y: d.topRight.y * h)
        filter.bottomLeft = CGPoint(x: d.bottomLeft.x * w, y: d.bottomLeft.y * h)
        filter.bottomRight = CGPoint(x: d.bottomRight.x * w, y: d.bottomRight.y * h)
        guard let out = filter.outputImage, out.extent.width > w * 0.4 else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }

    private static func scaled(_ image: CGImage, _ zoom: Double) -> CGImage? {
        let out = CIImage(cgImage: image).transformed(by: CGAffineTransform(scaleX: zoom, y: zoom))
        return CIContext().createCGImage(out, from: out.extent)
    }

    private static func recognize(_ image: CGImage, correct: Bool) throws -> [ScanText] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ja-JP", "en-US"]
        request.usesLanguageCorrection = correct
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { o in
            guard let top = o.topCandidates(1).first else { return nil }
            let q = [o.topLeft, o.topRight, o.bottomRight, o.bottomLeft].flatMap { [Double($0.x), 1 - Double($0.y)] }
            return ScanText(t: top.string, q: q, c: Double(top.confidence))
        }
    }
}

struct DocumentCamera: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done(scan.pageCount > 0 ? scan.imageOfPage(at: 0) : nil)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { done(nil) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { done(nil) }
    }
}
