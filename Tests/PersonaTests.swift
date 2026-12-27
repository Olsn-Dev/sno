import Foundation
import Testing
@testable import Sno

@Suite struct PersonaTests {
    @Test func standardAddsNothingAndAChoiceAddsTheTone() throws {
        let defaults = try #require(UserDefaults(suiteName: "persona-\(UUID().uuidString)"))
        #expect(Persona.rules(defaults) == "")
        defaults.set("viking", forKey: SnowVoice.key)
        defaults.set("grounded", forKey: SnowAttitude.key)
        #expect(Persona.rules(defaults).contains("viking"))
        #expect(Persona.rules(defaults).contains("på jorden"))
    }
}
