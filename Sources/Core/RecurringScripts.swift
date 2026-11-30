import Foundation

enum ScriptOutput: Codable, Equatable {
    case internalLog
    case appendFile(path: String)
    var filePath: String? { if case .appendFile(let path) = self { return path }; return nil }
}

struct ScriptDefinition: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = "New Script"
    var program = ""
    var arguments = ""
    var workingDirectory = FileManager.default.homeDirectoryForCurrentUser.path
    var shell = "/bin/zsh"
    var output = ScriptOutput.internalLog
    var schedule = RequestSchedule.manual
    var enabled = false
    var timeout: TimeInterval?

    static func expandedPath(_ path: String) -> String { (path as NSString).expandingTildeInPath }
    var validationError: String? {
        guard (1...80).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count) else { return "Use a name between 1 and 80 characters." }
        guard !program.isEmpty, !program.contains("\0"), !arguments.contains("\0"), arguments.utf8.count <= 1_048_576 else { return "Enter a program and arguments without NUL characters (arguments up to 1 MiB)." }
        var directory: ObjCBool = false
        let cwd = Self.expandedPath(workingDirectory)
        guard cwd.hasPrefix("/"), !cwd.contains("\0"), FileManager.default.fileExists(atPath: cwd, isDirectory: &directory), directory.boolValue else { return "Choose an existing absolute working directory." }
        let shellPath = Self.expandedPath(shell)
        guard shellPath.hasPrefix("/"), !shellPath.contains("\0"), FileManager.default.isExecutableFile(atPath: shellPath) else { return "Choose an executable shell supporting -c." }
        if program.contains("/") {
            let path = Self.expandedPath(program)
            let absolute = path.hasPrefix("/") ? path : (cwd as NSString).appendingPathComponent(path)
            directory = false
            guard FileManager.default.fileExists(atPath: absolute, isDirectory: &directory), !directory.boolValue, FileManager.default.isExecutableFile(atPath: absolute) else { return "The selected program must be an executable file. Scripts need an executable bit and a shebang." }
        }
        if let path = output.filePath {
            let expanded = Self.expandedPath(path)
            guard expanded.hasPrefix("/"), !expanded.contains("\0"), !(expanded as NSString).lastPathComponent.isEmpty else { return "Choose an absolute output file path." }
        }
        guard schedule.isValid else { return "Use an interval of 1–525,600 minutes or a valid daily time." }
        if let timeout, !timeout.isFinite || timeout <= 0 { return "Timeout must be a positive number of seconds." }
        return nil
    }
}

struct ScriptRun: Codable, Identifiable {
    var id = UUID()
    var scriptID: UUID
    var name: String
    var started: Date
    var duration: TimeInterval = 0
    var exitCode: Int32?
    var signal: Int32?
    var outcome = "Running"
    var output = Data()
    var truncated = false
    var filePath: String?
}

struct ScriptState: Codable {
    var version = 1
    var enabled = false
    var scripts: [ScriptDefinition] = []
    var history: [ScriptRun] = []
    var lastDailyRuns: [String: Date] = [:]
}

struct ScriptError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// A nil directory is memory-only and never reads the user's script definitions.
final class ScriptStore {
    static var defaultDirectory: URL { RequestStore.defaultDirectory.deletingLastPathComponent().appendingPathComponent("RecurringScripts", isDirectory: true) }
    let directory: URL?
    private(set) var state = ScriptState()
    private(set) var loadError: String?
    init(directory: URL? = nil) {
        self.directory = directory
        guard let directory else { return }
        let file = directory.appendingPathComponent("state.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: file.path)
            guard (attrs[.size] as? NSNumber)?.intValue ?? Int.max <= 32 * 1_048_576 else { throw ScriptError("Script data is too large.") }
            var decoded = try JSONDecoder().decode(ScriptState.self, from: Data(contentsOf: file))
            guard decoded.version == 1, Set(decoded.scripts.map(\.id)).count == decoded.scripts.count else { throw ScriptError("Invalid script data.") }
            decoded.history = Array(decoded.history.prefix(100))
            for index in decoded.history.indices {
                if decoded.history[index].outcome == "Running" { decoded.history[index].outcome = "Interrupted" }
                if decoded.history[index].output.count > 65_536 {
                    decoded.history[index].output = Data(decoded.history[index].output.prefix(65_536)); decoded.history[index].truncated = true
                }
            }
            state = decoded
        } catch { loadError = "Saved scripts could not be loaded. Reset Recurring Scripts to replace the saved data." }
    }
    func update(replacingUnreadableData: Bool = false, _ change: (inout ScriptState) -> Void) throws {
        guard loadError == nil || replacingUnreadableData else { throw ScriptError(loadError!) }
        var candidate = state; change(&candidate)
        candidate.history = Array(candidate.history.prefix(100))
        if let directory {
            do {
                let fm = FileManager.default
                try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
                let data = try JSONEncoder().encode(candidate)
                guard data.count <= 32 * 1_048_576 else { throw ScriptError("Script data exceeds the 32 MiB storage limit.") }
                let file = directory.appendingPathComponent("state.json")
                try data.write(to: file, options: .atomic)
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            } catch { throw ScriptError("Could not save script data. Check disk space and folder access.") }
        }
        state = candidate; loadError = nil
    }
}
