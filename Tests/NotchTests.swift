import CoreGraphics
import Foundation
import Testing
@testable import Sno

@MainActor
struct NotchTests {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func theNotchIsWhatTheScreenLeavesBetweenItsTwoAreas() {
        let geometry = NotchGeometry(screen: screen, topInset: 32, leftArea: 663.5, rightArea: 663.5)
        #expect(geometry.hasNotch)
        #expect(geometry.notch == CGRect(x: 663.5, y: 950, width: 185, height: 32))
        #expect(geometry.frame(width: 540, height: 268).maxY == screen.maxY)
        #expect(geometry.frame(width: 540, height: 268).midX == screen.midX)
    }

    @Test func aScreenWithoutANotchGetsAStripAtTheTop() {
        let second = CGRect(x: 1512, y: 100, width: 1920, height: 1080)
        let geometry = NotchGeometry(screen: second, topInset: 0, leftArea: nil, rightArea: nil)
        #expect(!geometry.hasNotch)
        #expect(geometry.top == 0)
        #expect(geometry.notch.midX == second.midX)
        #expect(geometry.notch.maxY == second.maxY)
    }

    @Test func contentStaysBelowAReservedStripThatHasNoMeasuredNotch() {
        let geometry = NotchGeometry(screen: screen, topInset: 38, leftArea: nil, rightArea: nil)
        #expect(!geometry.hasNotch)
        #expect(geometry.top == 38)
    }

    @Test func onAScreenWithAnIslandSnoHangsBelowTheMenuBar() {
        let geometry = NotchGeometry(screen: screen, topInset: 0, leftArea: nil, rightArea: nil, island: true,
                                     menuBar: 44)
        #expect(!geometry.hasNotch)
        #expect(geometry.top == 0)
        for frame in [geometry.notch, geometry.earsFrame, geometry.frame(width: 540, height: 300)] {
            #expect(frame.maxY == screen.maxY - 44)
            #expect(frame.midX == screen.midX)
        }
        // With the menu bar hidden the island is still there.
        let hidden = NotchGeometry(screen: screen, topInset: 0, leftArea: nil, rightArea: nil, island: true)
        #expect(hidden.notch.maxY == screen.maxY - 38)
    }

    @Test func thePathShowsTheLevelsAroundTheNextOne() {
        let levels = { (passed: Int) in
            (1...12).map { NotchPath.Level(number: $0, topic: "\($0)", passed: $0 <= passed) }
        }
        #expect(NotchPath.window(levels(0)).map(\.number) == Array(1...6))
        #expect(NotchPath.window(levels(5)).map(\.number) == Array(4...9))
        #expect(NotchPath.window(levels(12)).map(\.number) == Array(7...12))
        #expect(NotchPath.window(Array(levels(0).prefix(3))).count == 3)
    }

    @Test func theButtonOpensTheLevelItNames() throws {
        let store = try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
        store.update("a") {
            for topic in ["A", "B"] { $0.record(topic: topic, score: 0) }
            $0.minutesPerDay = 90
            $0.planReady = true
        }
        let level = NotchPath.Level(number: 2, topic: "B", passed: false)
        let path = NotchPath(course: "a", name: "Kurs", shown: [level], left: 1, next: level, daysToExam: 3, isPlanned: true)
        let state = AppState()
        state.openNotchPath(path, store: store)
        #expect(state.studySession?.isLevel == true)
        #expect(state.studySession?.topic == "B")
    }

    @Test func snoAtTheNotchKeepsTheAppRunning() {
        #expect(AppDelegate.quitsWithItsWindow(notchOn: false))
        #expect(!AppDelegate.quitsWithItsWindow(notchOn: true))
    }
}
