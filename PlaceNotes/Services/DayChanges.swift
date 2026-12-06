import Combine
import Foundation

/// Each new day, heard on the main thread: at midnight, and when the clock
/// or the time zone moves it.
enum DayChanges {
    /// One for the app's life, for the reason `StoreSaves.publisher` is:
    /// a publisher made again at each drawing loses what it heard just
    /// before, and the screen keeps yesterday.
    static let publisher: AnyPublisher<Void, Never> = {
        NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .map { _ in () }
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }()
}
