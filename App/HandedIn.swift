import Foundation

extension AppState {
    /// The calendar link does not say what is handed in, so the student ticks it off. A deadline that is moved gets
    /// another id and shows again, since a tick must never hide something new.
    func isHandedIn(_ event: EventItem) -> Bool { event.deadline != nil && handedIn.contains(event.id) }

    func setHandedIn(_ id: String, _ done: Bool) {
        if done { handedIn.insert(id) } else { handedIn.remove(id) }
    }
}
