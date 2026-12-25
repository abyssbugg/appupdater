import Foundation
import AppUpdaterCore

extension AppState {
    func updateNavigation(_ mutate: (inout NavigationState) -> Void) {
        var next = navigationState
        mutate(&next)
        guard next != navigationState else { return }
        navigationState = next
        try? navigationStore.save(next)
    }
}
