import SwiftData

extension PersistentModel {
    /// False once the model was deleted, saved or not, and for one that was
    /// never inserted. A deleted model still lists what its relationships
    /// held, and reading an attribute of one of those that was never loaded
    /// traps.
    var isLive: Bool { !isDeleted && modelContext != nil }
}
