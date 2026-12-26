import AppKit
import SwiftUI

/// Lengths in minutes.
struct FocusPlan: Equatable, Sendable {
    var work: Int
    var shortBreak: Int
    var longBreak: Int
    /// Every this many work passes the break is the long one.
    var rounds: Int

    static let standardOwn = FocusPlan(work: 45, shortBreak: 10, longBreak: 20, rounds: 3)

    var stored: [Int] { [work, shortBreak, longBreak, rounds] }

    init(work: Int, shortBreak: Int, longBreak: Int, rounds: Int) {
        (self.work, self.shortBreak, self.longBreak, self.rounds) = (work, shortBreak, longBreak, rounds)
    }

    init?(stored: [Int]) {
        guard stored.count == 4, stored.allSatisfy({ $0 > 0 }) else { return nil }
        self.init(work: stored[0], shortBreak: stored[1], longBreak: stored[2], rounds: stored[3])
    }

    /// Where the timer is after this many seconds of running.
    func phase(at elapsed: TimeInterval) -> FocusPhase {
        let cycle = (0..<rounds).flatMap { index in
            [(true, index, work), (false, index, index == rounds - 1 ? longBreak : shortBreak)]
        }
        let total = TimeInterval(cycle.reduce(0) { $0 + $1.2 } * 60)
        var into = max(0, elapsed).truncatingRemainder(dividingBy: total)
        var passed = (max(0, elapsed) / total).rounded(.down) * TimeInterval(cycle.count)
        for (isWork, index, minutes) in cycle {
            let length = TimeInterval(minutes * 60)
            if into < length {
                return FocusPhase(number: Int(passed), isWork: isWork, round: index + 1, length: length, left: length - into)
            }
            into -= length
            passed += 1
        }
        return FocusPhase(number: 0, isWork: true, round: 1, length: TimeInterval(work * 60), left: TimeInterval(work * 60))
    }
}

struct FocusPhase: Equatable {
    /// Counts every work pass and break since the start.
    let number: Int
    let isWork: Bool
    let round: Int
    let length: TimeInterval
    let left: TimeInterval
}

enum FocusMethod: String, CaseIterable {
    case pomodoro, long, block, own

    var name: String {
        switch self {
        case .pomodoro: "Pomodoro 25/5"
        case .long: "52/17"
        case .block: "90/20"
        case .own: String(localized: "Egna tider")
        }
    }

    func plan(own: FocusPlan) -> FocusPlan {
        switch self {
        case .pomodoro: FocusPlan(work: 25, shortBreak: 5, longBreak: 15, rounds: 4)
        case .long: FocusPlan(work: 52, shortBreak: 17, longBreak: 17, rounds: 1)
        case .block: FocusPlan(work: 90, shortBreak: 20, longBreak: 20, rounds: 1)
        case .own: own
        }
    }
}

/// Time is counted from the clock, so that a sleeping Mac does not stop it.
struct FocusClock: Equatable {
    var startedAt: Date?
    var before: TimeInterval = 0

    var isRunning: Bool { startedAt != nil }

    func elapsed(at now: Date) -> TimeInterval { before + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0) }
}

extension AppState {
    var focusPlan: FocusPlan { focusMethod.plan(own: focusOwn) }

    func toggleFocus(now: Date = .now) {
        if focus.isRunning {
            focus = FocusClock(before: focus.elapsed(at: now))
        } else {
            focus.startedAt = now
        }
        ringAtEachChange()
    }

    func resetFocus() {
        focus = FocusClock()
        ringAtEachChange()
    }

    /// Lives here and not in the card, so that it rings also while another page is open.
    private func ringAtEachChange() {
        focusBell?.cancel()
        guard focus.isRunning else { return }
        focusBell = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.focus.isRunning else { return }
                let phase = self.focusPlan.phase(at: self.focus.elapsed(at: .now))
                try? await Task.sleep(for: .seconds(phase.left + 0.1))
                guard !Task.isCancelled else { return }
                NSSound(named: "Glass")?.play()
            }
        }
    }
}
