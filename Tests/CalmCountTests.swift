import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct CalmCountTests {
    @Test func theCalmViewCountsOnlyWhatNeedsSomething() {
        let state = AppState(store: .inMemory())
        state.mails = [MailThread(sender: "A", subject: "Fråga", messages: [], date: .now, unread: true, need: .answer),
                       MailThread(sender: "B", subject: "Nytt", messages: [], date: .now, unread: true)]
        #expect(state.unreadCount == 2)
        state.mailCalm = true
        #expect(state.unreadCount == 1)
    }
}
