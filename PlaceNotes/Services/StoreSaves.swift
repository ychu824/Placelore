import Combine
import CoreData
import Foundation
import SwiftData

/// Every save of the store, heard on the main thread. iOS 17 never posts
/// `ModelContext.didSave` (seen on 17.2); the Core Data context under the
/// store posts its own there, and both do on later systems. A save can be
/// heard more than once.
enum StoreSaves {
    /// One for the app's life: SwiftUI cannot tell a publisher made again
    /// at each drawing from the last one, subscribes again, and a save
    /// heard just before is lost on its way to the main thread.
    static let publisher: AnyPublisher<Void, Never> = {
        Publishers.Merge(
            NotificationCenter.default.publisher(for: ModelContext.didSave),
            NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave)
        )
        .map { _ in () }
        .receive(on: DispatchQueue.main)
        .eraseToAnyPublisher()
    }()
}
