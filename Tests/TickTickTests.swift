import Foundation
import Testing
@testable import Sno

/// Stands in for TickTick. The answers are made up, shaped like the documentation's examples.
private final class FakeTickTick: @unchecked Sendable {
    var requests: [URLRequest] = []
    var status = 200
    var offline = false
    var members = "[]"
    var cancels = false
    /// Run once, while the answer to the list of open tasks is on its way.
    var meanwhile: (@MainActor @Sendable () async -> Void)?
    var open = """
    [{"id":"a","projectId":"p1","title":"Utan datum"},
     {"id":"b","projectId":"p1","title":"Heldag","isAllDay":true,"timeZone":"Europe/Stockholm",
      "dueDate":"2026-03-04T23:00:00+0000","priority":5},
     {"id":"c","projectId":"inbox1","title":"Med tid","isAllDay":false,"dueDate":"2026-03-05T09:30:00.000+0000"}]
    """

    private func answerOpen() async -> String {
        let old = open
        if let action = meanwhile {
            meanwhile = nil
            await action()
        }
        return old
    }

    var client: TickTickClient {
        TickTickClient { request in
            if self.offline { throw URLError(.notConnectedToInternet) }
            if self.cancels { throw URLError(.cancelled) }
            self.requests.append(request)
            let path = request.url!.path()
            let body: String = switch path {
            case "/open/v1/project": #"[{"id":"p0","name":"Delad","permission":"read"},{"id":"p1","name":"Skola"}]"#
            case "/open/v1/task/filter": await self.answerOpen()
            case "/open/v1/task/completed": "[]"
            case "/open/v1/task": #"{"id":"new","projectId":"p1","title":"Ny"}"#
            case "/open/v1/project/p1/members": self.members
            default: ""
            }
            return (Data(body.utf8), self.status)
        }
    }
}

@MainActor @Suite struct TickTickTests {
    private let fake = FakeTickTick()
    private let file = TaskFile(url: URL.temporaryDirectory.appending(path: "SnoTests-\(UUID().uuidString)/tasks.json"))
    private let services: TickTickServices

    init() {
        services = TickTickServices(client: fake.client, vault: .memory())
    }

    private func connected() async -> AppState {
        let state = AppState(store: .inMemory(), taskFile: file, tickTick: services)
        state.addTask("Bara i Snø")
        await state.connectTickTick(token: " hemlig ")
        state.tickTickList = "p1"
        return state
    }

    private func task(_ title: String, in state: AppState) -> TaskItem { state.tasks.first { $0.title == title }! }

    @Test func tasksComeInAndTheKeyOnlyGoesToTickTick() async {
        let state = await connected()
        #expect(state.tickTickConnected && state.tickTickProblem == nil && state.calendarToClaude == nil)
        #expect(Set(state.tasks.map(\.title)) == ["Bara i Snø", "Utan datum", "Heldag", "Med tid"])
        #expect(task("Utan datum", in: state).due == nil)
        let day = task("Heldag", in: state)
        #expect(day.isAllDay && day.important && day.tag == "Skola")
        #expect(Swedish.calendar.dateComponents([.month, .day, .hour], from: day.due!) == DateComponents(month: 3, day: 5, hour: 0))
        #expect(task("Med tid", in: state).due != nil)
        #expect(state.tickTickLists.map(\.name) == ["Inkorgen", "Delad", "Skola"])
        #expect(fake.requests.allSatisfy { $0.url?.host() == "api.ticktick.com" && $0.url?.scheme == "https" })
        #expect(fake.requests.allSatisfy { !$0.url!.absoluteString.contains("hemlig") })
        // Local tasks are never uploaded by connecting.
        #expect(!fake.requests.contains { $0.url?.path() == "/open/v1/task" })
    }

    @Test func nothingIsLostWhenTickTickFails() async {
        let state = await connected()
        fake.offline = true
        await state.refreshTickTick(asked: true)
        #expect(state.tasks.count == 4 && state.tickTickProblem != nil)
        fake.offline = false
        fake.status = 401
        await state.refreshTickTick(asked: true)
        #expect(state.tasks.count == 4 && state.tickTickProblem == TickTickError.badToken.errorDescription)
        fake.status = 200
        fake.open = "trasigt"
        await state.refreshTickTick(asked: true)
        #expect(state.tasks.count == 4)
        // And the tasks are there after a restart without a network.
        #expect(AppState(store: .inMemory(), taskFile: file, tickTick: services).tasks.count == 4)
    }

    @Test func checkingOffIsSentOnceAndUndoneIfItFails() async {
        let state = await connected()
        fake.status = 500
        await state.toggleTask(task("Utan datum", in: state).id)?.value
        #expect(!task("Utan datum", in: state).done && state.tickTickProblem != nil)
        fake.status = 200
        fake.open = "[]"
        fake.requests = []
        await state.toggleTask(task("Utan datum", in: state).id)?.value
        #expect(fake.requests.first?.url?.path() == "/open/v1/project/p1/task/a/complete")
        // Done this week still counts, and cannot be unchecked from Snø.
        #expect(task("Utan datum", in: state).done)
        #expect(state.toggleTask(task("Utan datum", in: state).id) == nil && task("Utan datum", in: state).done)
    }

    @Test func aNewTaskIsCreatedThereOnce() async {
        let state = await connected()
        await state.addTask("Ny")?.value
        #expect(state.tasks.filter { $0.title == "Ny" }.count == 1 && task("Ny", in: state).remote?.id == "new")
        fake.status = 500
        fake.requests = []
        await state.addTask("Misslyckas")?.value
        #expect(task("Misslyckas", in: state).remote == nil && fake.requests.count == 1)
    }

    @Test func anOldAnswerDoesNotUndoAClick() async {
        let state = await connected()
        let id = task("Utan datum", in: state).id
        let after = #"[]"#
        fake.meanwhile = { [fake] in
            fake.open = after
            await state.toggleTask(id)?.value
        }
        await state.refreshTickTick(asked: true)
        #expect(task("Utan datum", in: state).done)
        fake.meanwhile = { [fake] in
            fake.open = #"[{"id":"new","projectId":"p1","title":"Ny"}]"#
            await state.addTask("Ny")?.value
        }
        await state.refreshTickTick(asked: true)
        #expect(state.tasks.filter { $0.title == "Ny" }.count == 1)
    }

    @Test func aCancelledFetchIsNoProblemAndNotesStayOut() async {
        let state = await connected()
        fake.cancels = true
        await state.refreshTickTick(asked: true)
        #expect(state.tickTickProblem == nil && state.tasks.count == 4)
        fake.cancels = false
        fake.open = #"[{"id":"n","projectId":"p1","title":"Anteckning","kind":"NOTE"}]"#
        await state.refreshTickTick(asked: true)
        #expect(!state.tasks.contains { $0.title == "Anteckning" })
    }

    @Test func noListIsPickedForTheStudent() async {
        let state = AppState(store: .inMemory(), taskFile: file, tickTick: services)
        await state.connectTickTick(token: "hemlig")
        fake.requests = []
        await state.addTask("Ny")?.value
        #expect(state.tickTickList == nil && fake.requests.isEmpty && state.tickTickProblem != nil)
    }

    @Test func inASharedListOnlyTheStudentsOwnTasksShow() async {
        fake.members = #"[{"username":"jag@example.com","self":true},{"username":"annan@example.com","self":false}]"#
        fake.open = """
        [{"id":"1","projectId":"p1","title":"Min","assigneeUsername":"jag@example.com"},
         {"id":"2","projectId":"p1","title":"Annans","assigneeUsername":"annan@example.com"},
         {"id":"3","projectId":"p1","title":"Ingens"},
         {"id":"4","projectId":"inbox1","title":"Inkorgens"}]
        """
        let state = await connected()
        await state.refreshTickTick(asked: true)
        #expect(Set(state.tasks.map(\.title)) == ["Bara i Snø", "Min", "Inkorgens"])
        state.tickTickUnassigned = true
        await state.refreshTickTick(asked: true)
        #expect(Set(state.tasks.map(\.title)) == ["Bara i Snø", "Min", "Ingens", "Inkorgens"])
        state.tickTickUnassigned = false
        await state.refreshTickTick(asked: true)
        // A new task there is assigned to the student, or it would vanish at the next fetch.
        fake.requests = []
        await state.addTask("Ny")?.value
        #expect(fake.requests.map { $0.url!.path() } == ["/open/v1/task", "/open/v1/task/assign"])
    }

    @Test func disconnectingKeepsOnlyTheOwnTasks() async {
        let state = await connected()
        state.deleteTask(task("Heldag", in: state).id)
        #expect(state.tasks.count == 4)
        state.disconnectTickTick()
        #expect(state.tasks.map(\.title) == ["Bara i Snø"] && services.vault.load() == nil)
    }

    @Test func theAppShowsNoMadeUpData() {
        let state = AppState(store: .inMemory(), taskFile: file)
        #expect(state.tasks.isEmpty && state.events.isEmpty && state.mails.isEmpty && state.notices().isEmpty)
        #expect(state.courses.allSatisfy { $0.assignments.isEmpty && $0.announcements.isEmpty && $0.progress == 0 })
        let own = MockData.courses[0].id
        state.setMaterialCourses([own])
        #expect(state.courses.map(\.id) == [own])
        state.setMaterialCourses([])
        #expect(state.courses.map(\.id) == [own])
    }
}
