import Foundation
import Vision

/// Reads the text in an image with Apple's on-device Vision framework. Nothing leaves the Mac.
enum TextRecognizer {
    /// The image's text, one line per line found; empty when there is none or the image can't be read.
    static func text(in imageURL: URL) async -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do {
            let observations = try await request.perform(on: imageURL)
            return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        } catch {
            NSLog("Pasteds: text recognition failed: \(error.localizedDescription)")
            return ""
        }
    }
}
