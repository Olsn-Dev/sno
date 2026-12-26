import AppKit
import Testing
@testable import Sno

@Suite struct ThemeTests {
    @Test(arguments: MascotPose.allCases)
    func everyPoseHasAnImage(pose: MascotPose) {
        #expect(NSImage(named: pose.rawValue) != nil)
    }

    @Test func snoSleepsAtNight() {
        #expect(MascotPose.greeting(hour: 23) == .sleeping)
        #expect(MascotPose.greeting(hour: 5) == .sleeping)
        #expect(MascotPose.greeting(hour: 6) == .waving)
    }

    @Test func automaticFollowsTheSystemAppearance() {
        #expect(ThemeChoice.automatic.theme(systemIsDark: false) == .nysno)
        #expect(ThemeChoice.automatic.theme(systemIsDark: true) == .polarnatt)
    }

    @Test(arguments: [ThemeChoice.nysno, .polarnatt, .stugan])
    func aChosenThemeIgnoresTheSystemAppearance(choice: ThemeChoice) {
        #expect(choice.theme(systemIsDark: true) == choice.theme(systemIsDark: false))
    }
}
