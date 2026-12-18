// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

/// Brings another app window to the foreground.
@MainActor
protocol TabGroupsWindowActivating {
    func activateWindow(_ windowUUID: WindowUUID)
}

@MainActor
struct SceneTabGroupsWindowActivator: TabGroupsWindowActivating {
    func activateWindow(_ windowUUID: WindowUUID) {
        guard let scene = UIApplication.shared.connectedScenes.first(where: {
            ($0.delegate as? SceneDelegate)?.sceneCoordinator?.windowUUID == windowUUID
        }) else { return }
        UIApplication.shared.requestSceneSessionActivation(scene.session, userActivity: nil, options: nil) { error in
            DefaultLogger.shared.log("Could not activate tab group window: \(error)", level: .warning, category: .tabs)
        }
    }
}
