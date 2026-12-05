import Foundation
import SwiftData

extension PersistentModel {
    /// False once the model was deleted, saved or not, and for one that was
    /// never inserted. A deleted model still lists what its relationships
    /// held, and reading an attribute of one of those that was never loaded
    /// traps.
    var isLive: Bool { !isDeleted && modelContext != nil }
}

extension ModelContext {
    /// The model with this identifier, nil once it was deleted. `model(for:)`
    /// hands out an instance for an identifier that is gone, and the first
    /// attribute read of that instance traps.
    func liveModel<Model: PersistentModel>(_ type: Model.Type = Model.self, for id: PersistentIdentifier) -> Model? {
        var descriptor = FetchDescriptor<Model>(predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        return (try? fetch(descriptor))?.first
    }
}
