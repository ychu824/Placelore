import Foundation
import SwiftData

/// The key in the defaults under which a store is marked as having had
/// something done to it, once. The debug and the release build are one app
/// on a device: a store each, and the defaults in common. A mark that did
/// not name its store would be left by whichever build ran first, and the
/// other build's store would never get its turn.
enum StoreMark {
    static func key(_ name: String, for container: ModelContainer) -> String {
        let stores = container.configurations.map { $0.url.lastPathComponent }.sorted()
        return ([name] + stores).joined(separator: ".")
    }
}
