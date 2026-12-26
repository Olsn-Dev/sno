import AppKit
import SwiftUI

/// Counts a two-finger swipe sideways as one step, however long it is.
struct SwipeCounter {
    private var sideways: CGFloat = 0
    private var upright: CGFloat = 0
    private var done = false

    /// 1 is forward and -1 back, as pages turn when fingers move left and right.
    mutating func add(dx: CGFloat, dy: CGFloat, began: Bool) -> Int? {
        if began { self = SwipeCounter() }
        guard !done else { return nil }
        sideways += dx
        upright += dy
        guard abs(sideways) > 50, abs(sideways) > 2 * abs(upright) else { return nil }
        done = true
        return sideways < 0 ? 1 : -1
    }
}

private struct WeekSwipe: ViewModifier {
    let turn: (Int) -> Void
    @Environment(AppState.self) private var state
    @State private var hovering = false
    @State private var monitor: Any?
    @State private var counter = SwipeCounter()

    func body(content: Content) -> some View {
        content
            .onHover { hovering = $0 }
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                    // The momentum after the fingers have left is not another swipe.
                    guard hovering, state.overlay == nil, event.momentumPhase == [], event.phase != [] else { return event }
                    if let step = counter.add(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY,
                                              began: event.phase.contains(.began)) {
                        turn(step)
                    }
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}

extension AnyTransition {
    /// The new week comes in from the side it lies on and pushes the old one out.
    static func week(_ direction: Int) -> AnyTransition {
        .push(from: direction > 0 ? .trailing : .leading)
    }
}

extension View {
    func swipesWeeks(_ turn: @escaping (Int) -> Void) -> some View { modifier(WeekSwipe(turn: turn)) }
}
