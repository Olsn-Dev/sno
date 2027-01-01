import Foundation

/// Runs an installed AI program in an empty folder, with nothing from Snø's own environment.
enum CLIProcess {
    /// The program of one request, so that a stopped question also ends it.
    private final class Running: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var stopped = false

        func started(_ process: Process) {
            lock.withLock {
                self.process = process
                if stopped { process.terminate() }
            }
        }

        func stop() {
            lock.withLock {
                stopped = true
                if process?.isRunning == true { process?.terminate() }
            }
        }
    }

    /// A detached task does not hear that its caller was cancelled, so it is told here.
    private static func stoppable<T: Sendable>(_ work: @escaping @Sendable (Running) throws -> T) async throws -> T {
        let running = Running()
        return try await withTaskCancellationHandler {
            // The work waits for the program, so it has a thread of its own. Swift's shared threads are few, and with
            // many questions at once they would all be waiting, with none left to send the questions.
            let result = await withCheckedContinuation { continuation in
                Thread.detachNewThread { continuation.resume(returning: Result { try work(running) }) }
            }
            try Task.checkCancellation()
            return try result.get()
        } onCancel: {
            running.stop()
        }
    }

    /// Built from nothing rather than filtered, so no API key, token or endpoint override can leak in.
    static func environment(from parent: [String: String]) -> [String: String] {
        var environment = ["PATH": "/usr/bin:/bin"]
        for key in ["HOME", "USER", "TMPDIR", "LANG"] {
            environment[key] = parent[key]
        }
        return environment
    }

    /// `files` are written to the folder before the program starts, so that it picks up those and no others.
    /// Every JSON line of the output is shown to `check`, and the program is stopped at once if it throws.
    static func run(_ executable: URL, _ arguments: [String], input: Data? = nil, files: [String: String] = [:],
                    check: @escaping @Sendable ([String: Any]) throws -> Void = { _ in }) async throws -> Data {
        try await stoppable { running in
            let folder = URL.temporaryDirectory.appending(path: "Clade-\(UUID().uuidString)",
                                                          directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            for (path, contents) in files {
                let file = folder.appending(path: path)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(contents.utf8).write(to: file)
            }

            let process = Process()
            let output = Pipe()
            let stdin = Pipe()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = environment(from: ProcessInfo.processInfo.environment)
            process.currentDirectoryURL = folder
            process.standardInput = input == nil ? FileHandle.nullDevice : stdin
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            running.started(process)

            let timeout = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 300, execute: timeout)
            defer { timeout.cancel() }

            if let input {
                let writer = stdin.fileHandleForWriting
                // A process that exits early must give an error here, not a signal that ends the app.
                _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
                DispatchQueue.global().async {
                    try? writer.write(contentsOf: input)
                    try? writer.close()
                }
            }

            var data = Data()
            var checked = 0
            while true {
                let chunk = output.fileHandleForReading.availableData
                if chunk.isEmpty { break }
                data.append(chunk)
                while let newline = data[checked...].firstIndex(of: 0x0A) {
                    if let event = try? JSONSerialization.jsonObject(with: data[checked..<newline]) as? [String: Any] {
                        do {
                            try check(event)
                        } catch {
                            process.terminate()
                            throw error
                        }
                    }
                    checked = newline + 1
                }
            }
            process.waitUntilExit()
            return data
        }
    }

    /// A new empty folder with `files` in it. The caller removes it.
    static func folder(with files: [String: String]) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "Clade-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (path, contents) in files {
            let file = folder.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(contents.utf8).write(to: file)
        }
        return folder
    }

    /// For a program that is talked to back and forth. `respond` sees every JSON line and says what to send
    /// next and whether that was all. The program has ended when this returns, also after an error.
    static func talk(_ executable: URL, _ arguments: [String], in folder: URL, opening: Data,
                     respond: @escaping @Sendable ([String: Any]) throws -> (send: [Data], done: Bool)) async throws {
        try await stoppable { running in
            let process = Process()
            let output = Pipe()
            let stdin = Pipe()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = environment(from: ProcessInfo.processInfo.environment)
            process.currentDirectoryURL = folder
            process.standardInput = stdin
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            running.started(process)

            let writer = stdin.fileHandleForWriting
            // A process that exits early must give an error here, not a signal that ends the app.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            // Written from a queue of their own, so that a long message cannot block the reading.
            let writing = DispatchQueue(label: "sno.cli.writing")
            func send(_ line: Data) { writing.async { try? writer.write(contentsOf: line) } }

            // A program that does not end when asked to is killed, so that its folder can be removed.
            let stop: @Sendable () -> Void = {
                guard process.isRunning else { return }
                process.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                    if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                }
            }
            let timeout = DispatchWorkItem(block: stop)
            DispatchQueue.global().asyncAfter(deadline: .now() + 300, execute: timeout)
            defer {
                timeout.cancel()
                stop()
                process.waitUntilExit()
                writing.sync { try? writer.close() }
            }

            send(opening)
            var data = Data()
            while true {
                let chunk = output.fileHandleForReading.availableData
                if chunk.isEmpty { return }
                data.append(chunk)
                while let newline = data.firstIndex(of: 0x0A) {
                    let line = data[data.startIndex..<newline]
                    if let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] {
                        let next = try respond(event)
                        next.send.forEach(send)
                        if next.done { return }
                    }
                    data.removeSubrange(data.startIndex...newline)
                }
            }
        }
    }
}
