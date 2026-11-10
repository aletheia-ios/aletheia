//
//  PageActivityItem.swift
//  Aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import LinkPresentation
import UIKit

final class PageActivityItem: NSObject, UIActivityItemSource {
    private let image: UIImage
    private let title: String
    private let subtitle: String

    init(image: UIImage, title: String, subtitle: String) {
        self.image = image
        self.title = title
        self.subtitle = subtitle
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
        UIImage()
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        image
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        "\(title) · \(subtitle)"
    }

    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController)
        -> LPLinkMetadata?
    {
        let metadata = LPLinkMetadata()
        metadata.title = title

        metadata.originalURL = URL(
            fileURLWithPath: subtitle.replacingOccurrences(of: "/", with: " "))
        metadata.imageProvider = NSItemProvider(object: image)

        return metadata
    }
}
