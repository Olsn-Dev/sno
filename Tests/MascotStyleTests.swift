import AppKit
import Testing
@testable import Sno

@Suite struct MascotStyleTests {
    @Test func everyStyleHasEveryPose() {
        for style in MascotStyle.allCases {
            for pose in MascotPose.allCases {
                #expect(Bundle.main.image(forResource: style.image(pose)) != nil, "\(style.image(pose))")
            }
        }
    }

    @Test func onlyTheProfessorHasToBeEarned() {
        #expect(MascotStyle.allCases.filter { !$0.isOpen(days: 0) } == [.professor])
        #expect(!MascotStyle.professor.isOpen(days: Rank.igloo.days - 1))
        #expect(MascotStyle.professor.isOpen(days: Rank.igloo.days))
    }
}
