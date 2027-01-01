import Foundation

extension AppState {
    /// Which courses have uploaded files. Those are never hidden.
    func setMaterialCourses(_ keys: Set<String>) {
        guard !materialKnown || keys != materialCourses else { return }
        materialKnown = true
        materialCourses = keys
        keptCourses.formUnion(keys.filter { $0.hasPrefix("demo:") })
        reloadCourses()
    }

    /// The saved courses. In the app the made up demo content is gone, and demo courses show only if the student
    /// has put files in them.
    func reloadCourses() {
        let saved = store.courses()
        guard isLive else {
            courses = saved
            return
        }
        courses = saved.compactMap { course in
            if course.id.hasPrefix("demo:"), materialKnown,
               !materialCourses.contains(course.id), !keptCourses.contains(course.id) { return nil }
            return Course(id: course.id, name: course.name, code: course.code, progress: 0,
                          assignments: [], announcements: [], grade: "–")
        }
    }
}
