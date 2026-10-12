//
//  ImageLoader.swift
//  CallUIKit
//
//  Created by 朱继超 on 2023/9/1.
//

import Foundation
import UIKit
import Combine
import Kingfisher

/**
 private var cancellables = Set<AnyCancellable>()
 let imageURL = URL(string: "https://example.com/image.jpg")!
 
 ImageLoader.shared.loadImage(from: imageURL)
     .sink(receiveValue: { [weak self] image in
         self?.imageView.image = image
     })
     .store(in: &cancellables)
 */

/// An Image loader
public struct ImageLoader {
    public static let shared = ImageLoader()
    private static let imageSizes = NSCache<NSString, NSValue>()

    func cachedImageSize(from url: URL) -> CGSize? {
        return Self.imageSizes.object(forKey: url.absoluteString as NSString)?.cgSizeValue
    }
    
    /// Loads an image from the URL, including synchronous memory-cache hits.
    /// - Parameter url: Image URL.
    /// - Returns: A lazy, single-result publisher that delivers on main, then finishes.
    /// Cancellation cancels any active download. Failure delivers `nil`.
    public func loadImage(from url: URL) -> AnyPublisher<UIImage?, Never> {
        Deferred {
            var downloadTask: DownloadTask?
            // A cache hit can complete inside retrieveImage, before downstream demand
            // reaches a PassthroughSubject. Future retains that value until subscribed.
            return Future<UIImage?, Never> { promise in
                downloadTask = KingfisherManager.shared.retrieveImage(with: url) { result in
                    let image = try? result.get().image
                    if let image, image.size.width > 0, image.size.height > 0 {
                        Self.imageSizes.setObject(NSValue(cgSize: image.size), forKey: url.absoluteString as NSString)
                    }
                    promise(.success(image))
                }
            }
                .handleEvents(receiveCancel: { downloadTask?.cancel() })
                .eraseToAnyPublisher()
        }
        .receive(on: DispatchQueue.main)
        .eraseToAnyPublisher()
    }
}
