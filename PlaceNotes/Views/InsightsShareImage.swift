import CoreTransferable
import SwiftUI
import UIKit
import os

private let logger = Logger(subsystem: "dev.placelore.app", category: "InsightsShare")

/// A month as a PNG. It is drawn when the share sheet asks for it, and not
/// each time the report changes.
struct InsightsShareImage: Transferable, Sendable {
    static let width: CGFloat = 360

    let content: InsightsShareContent
    let colorScheme: ColorScheme

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { picture in
            guard let data = await picture.pngData() else {
                throw InsightsShareError.notDrawn
            }
            return data
        }
        .suggestedFileName { $0.content.fileName }
    }

    @MainActor
    func render(scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(
            content: InsightsShareCard(content: content)
                .environment(\.colorScheme, colorScheme)
                // The same picture whatever text size the phone is set to.
                .dynamicTypeSize(.large)
        )
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    @MainActor
    func pngData() -> Data? {
        guard let data = render()?.pngData() else {
            logger.error("The picture of \(content.month, privacy: .public) could not be drawn")
            return nil
        }
        return data
    }
}

enum InsightsShareError: Error {
    case notDrawn
}
