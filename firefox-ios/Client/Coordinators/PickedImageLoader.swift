// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import PhotosUI
import UIKit

protocol PickedImageLoading {
    func loadImage(from results: [PHPickerResult], completion: @escaping @MainActor (UIImage?) -> Void)
}

struct PickedImageLoader: PickedImageLoading {
    func loadImage(from results: [PHPickerResult], completion: @escaping @MainActor (UIImage?) -> Void) {
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        provider.loadObject(ofClass: UIImage.self) { object, _ in
            let image = object as? UIImage
            DispatchQueue.main.async { completion(image) }
        }
    }
}
