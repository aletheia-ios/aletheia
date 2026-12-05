//
//  PageImageLoader.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Kingfisher
import UIKit

@MainActor
final class PageImageLoader {
    enum FailureResponse: Equatable {
        case cancelled
        case superseded
        case refetch
        case fail
    }

    private weak var cell: PageCell?
    private let imageView: UIImageView
    private let progress: PageProgressView

    private var token: URL?
    private(set) var outcome = PageCell.Outcome.idle

    init(cell: PageCell, imageView: UIImageView, progress: PageProgressView) {
        self.cell = cell
        self.imageView = imageView
        self.progress = progress
    }

    isolated deinit {
        imageView.kf.cancelDownloadTask()
    }

    func reset() {
        imageView.kf.cancelDownloadTask()
        imageView.image = nil
        token = nil
        outcome = .idle
    }

    func stop() {
        imageView.kf.cancelDownloadTask()
    }

    func begin(_ page: ReaderPage) {
        token = page.url
        outcome = .loading

        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        imageView.accessibilityLabel = PageCopy.title(index: page.index)
        imageView.accessibilityIdentifier = "reader.page"
    }

    func load(_ page: ReaderPage, width: CGFloat, refresh: Bool) {
        guard let cell else { return }

        cell.setFailure(nil)
        progress.begin()

        #if DEBUG
            if DemoMode.holds("reader-page") { return }

            if DemoMode.faults("reader-page") {
                progress.end()
                outcome = .failed
                cell.setFailure(.failed)
                return
            }
        #endif

        imageView.kf.setImage(
            with: page.url,
            options: ReaderImage.options(
                headers: page.headers,
                width: width,
                scale: cell.traitCollection.displayScale,
                local: page.url.isFileURL,
                refresh: refresh
            ),
            progressBlock: { [weak self] received, total in
                guard let self, self.token == page.url else { return }
                self.progress.update(received: received, total: total)
            },
            completionHandler: { [weak self] result in
                guard let self, let cell = self.cell, self.token == page.url else { return }

                self.progress.end()

                switch result {
                case .success(let value):
                    let pixels = CGSize(
                        width: value.image.size.width * value.image.scale,
                        height: value.image.size.height * value.image.scale)
                    if max(pixels.width, pixels.height) > PageDownsampler.texture {
                        cell.onEvent?(page, .oversized(pixels))
                        self.imageView.image = nil
                        guard !refresh else {
                            self.outcome = .failed
                            cell.setFailure(.tooLarge)
                            return
                        }
                        cell.configure(with: page, width: width, refresh: true)
                        return
                    }
                    Signposts.end(.readerFirstPage)
                    self.imageView.accessibilityIdentifier = "reader.page.loaded"
                    self.outcome = .loaded
                    cell.setFailure(nil)
                    cell.onSized?(page, value.image.size)
                    cell.setNeedsLayout()
                case .failure(let error):
                    switch Self.response(to: error, refreshed: refresh) {
                    case .cancelled:
                        self.outcome = .cancelled
                    case .superseded:
                        return
                    case .refetch:
                        cell.configure(with: page, width: width, refresh: true)
                    case .fail:
                        self.outcome = .failed
                        cell.onEvent?(page, .failed(error))
                        cell.setFailure(ReaderPageError(error))
                    }
                }
            }
        )
    }

    static func response(to error: KingfisherError, refreshed: Bool) -> FailureResponse {
        if error.isTaskCancelled { return .cancelled }
        if error.isNotCurrentTask { return .superseded }
        if case .cacheError(reason: .imageNotExisting) = error, !refreshed { return .refetch }
        return .fail
    }
}
