//
//  PageExport.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Photos
import UIKit

@MainActor
final class PageExport {
    weak var events: (any ReaderControllerEvents)?
    weak var presenter: UIViewController?
    weak var view: UIView?
    var capturesViewport = false

    func wire(_ cell: PageCell) {
        cell.onShare = { [weak self] image, page in self?.share(image, page: page) }
        cell.onSave = { [weak self] image in self?.save(image) }
        cell.onCaptureSnapshot = { [weak self] in
            guard let self, capturesViewport, let view else { return nil }
            return Self.snapshot(of: view)
        }
        cell.onBookmark = { [weak self] page, snapshot in
            self?.events?.bookmark(page, snapshot: snapshot)
        }
    }

    func share(_ image: UIImage, page: ReaderPage) {
        guard let presenter, let view else { return }
        let caption = events?.shareCaption(for: page.chapter)
        let item = PageActivityItem(
            image: image,
            title: caption?.title ?? "",
            subtitle: caption?.subtitle ?? PageCopy.title(index: page.index)
        )

        let activity = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = view
        activity.popoverPresentationController?.sourceRect = CGRect(
            origin: CGPoint(x: view.bounds.midX, y: view.bounds.midY),
            size: .zero
        )
        presenter.present(activity, animated: true)
    }

    func save(_ image: UIImage) {
        Task { @MainActor in
            do {
                let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard status == .authorized || status == .limited else { throw SaveError.denied }

                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                events?.pageSaved(.success(()))
            } catch SaveError.denied {
                AppLog.shared.log(
                    "page save failed - photo library access denied", level: .warning,
                    category: .reader)
                events?.pageSaved(.failure(SaveError.denied))
            } catch {
                AppLog.shared.log("page save failed - \(error)", category: .reader)
                events?.pageSaved(.failure(error))
            }
        }
    }

    static func snapshot(of view: UIView) -> UIImage? {
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        return UIGraphicsImageRenderer(bounds: bounds).image { _ in
            view.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }
    }
}

private enum SaveError: DescribableError {
    case denied

    var errorDescription: String? { "Couldn't Save Page" }

    var failureReason: String? {
        "\(Constants.App.name) has no permission to add to your photo library. Allow it in the Settings app, under Apps > \(Constants.App.name) > Photos."
    }

    var isRetryable: Bool { false }
}
