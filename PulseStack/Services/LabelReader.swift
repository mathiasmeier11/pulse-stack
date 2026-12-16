import UIKit
import Vision

/// Lecture du texte sur l'appareil : aucune photo n'est envoyée à un service d'IA.
enum LabelReader {
    static func lines(in image: UIImage) async -> [String] {
        guard let cg = image.resized(maxSide: 2400).cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["fr-FR", "de-DE", "en-US"]
            request.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: cg).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        }.value
    }
}
