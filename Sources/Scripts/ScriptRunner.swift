import Foundation
import Darwin

struct ScriptResult {
    var exitCode: Int32?
    var signal: Int32?
    var output = Data()
    var truncated = false
    var failure: String?
}
protocol ScriptOperation: AnyObject { func cancel() }
protocol ScriptRunning: AnyObject {
    func start(_ definition: ScriptDefinition, completion: @escaping (ScriptResult) -> Void) -> ScriptOperation
}

final class ShellScriptRunner: ScriptRunning {
    private let pathProvider: (() throws -> String)?
    private let loginShell: String?
    /// Injection avoids reading a real user's shell configuration in tests.
    init(pathProvider: (() throws -> String)? = nil, loginShell: String? = nil) { self.pathProvider = pathProvider; self.loginShell = loginShell }
    func start(_ definition: ScriptDefinition, completion: @escaping (ScriptResult) -> Void) -> ScriptOperation {
        let operation = ShellScriptOperation()
        let provider = pathProvider
        let loginShell = loginShell
        DispatchQueue.global(qos: .utility).async {
            let result: ScriptResult
            do { result = try operation.execute(definition, pathProvider: provider, loginShell: loginShell) }
            catch { result = ScriptResult(failure: error.localizedDescription) }
            completion(result)
        }
        return operation
    }
}

/// All descriptors, children, and output belong to this worker. Only cancellation crosses threads.
private final class ShellScriptOperation: ScriptOperation {
    private let cancelled = Locked(false)
    func cancel() { cancelled.withValue { $0 = true } }
    private static func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    private static func accountShell() -> String {
        var account = passwd(), result: UnsafeMutablePointer<passwd>?
        var buffer = [CChar](repeating: 0, count: 65_536)
        return buffer.withUnsafeMutableBufferPointer { bytes in
            guard getpwuid_r(getuid(), &account, bytes.baseAddress!, bytes.count, &result) == 0,
                  result != nil, let shell = account.pw_shell else { return "/bin/zsh" }
            let path = String(cString: shell)
            return path.isEmpty ? "/bin/zsh" : path
        }
    }
    func execute(_ definition: ScriptDefinition, pathProvider: (() throws -> String)?, loginShell: String?) throws -> ScriptResult {
        if cancelled.snapshot { return ScriptResult(failure: "Cancelled") }
        if let error = definition.validationError { throw ScriptError(error) }
        let cwd = ScriptDefinition.expandedPath(definition.workingDirectory)
        var environment = ProcessInfo.processInfo.environment
        let path: String
        if let pathProvider { path = try pathProvider() }
        else {
            let loginShell = loginShell ?? Self.accountShell()
            let marker = "\0JimmyTweaksPATH\0"
            let probe = try child(executable: loginShell, arguments: ["-l", "-c", "printf '\\0JimmyTweaksPATH\\0%s\\0' \"$PATH\""],
                                  environment: environment, cwd: FileManager.default.homeDirectoryForCurrentUser.path, timeout: 5, destination: nil)
            guard probe.failure == nil, probe.exitCode == 0,
                  let range = probe.output.range(of: Data(marker.utf8)),
                  let end = probe.output[range.upperBound...].firstIndex(of: 0),
                  let discovered = String(data: probe.output[range.upperBound..<end], encoding: .utf8) else {
                throw ScriptError(cancelled.snapshot ? "Cancelled" : "Could not read the login shell PATH within five seconds. Check your shell startup configuration.")
            }
            path = discovered
        }
        if cancelled.snapshot { return ScriptResult(failure: "Cancelled") }
        environment["PATH"] = path; environment["PWD"] = cwd
        let program = ScriptDefinition.expandedPath(definition.program)
        let executable: String
        if program.contains("/") {
            executable = program.hasPrefix("/") ? program : (cwd as NSString).appendingPathComponent(program)
        } else {
            let candidates = path.split(separator: ":", omittingEmptySubsequences: false).map { component -> String in
                let folder = String(component)
                let base = folder.hasPrefix("/") ? folder : (cwd as NSString).appendingPathComponent(folder)
                return (base as NSString).appendingPathComponent(program)
            }
            guard let found = candidates.first(where: { Self.isExecutable($0) }) else { throw ScriptError("Program was not found in the login shell PATH.") }
            executable = found
        }
        guard Self.isExecutable(executable) else { throw ScriptError("The program is missing or is not an executable file.") }
        // Shell startup files can change directory; restore PWD immediately before the user's command.
        let command = "cd -- " + Self.quote(cwd) + " || exit\n" + Self.quote(executable) + (definition.arguments.isEmpty ? "" : " " + definition.arguments)
        return try child(executable: ScriptDefinition.expandedPath(definition.shell), arguments: ["-c", command], environment: environment,
                         cwd: cwd, timeout: definition.timeout, destination: definition.output.filePath.map(ScriptDefinition.expandedPath))
    }
    private static func isExecutable(_ path: String) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
    }

    private func child(executable: String, arguments: [String], environment: [String: String], cwd: String,
                       timeout: TimeInterval?, destination: String?) throws -> ScriptResult {
        if cancelled.snapshot { return ScriptResult(failure: "Cancelled") }
        var outputFD: Int32 = -1
        if let destination {
            // Nonblocking open rejects FIFOs/devices instead of stalling the worker.
            outputFD = open(destination, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC | O_NONBLOCK, 0o600)
            guard outputFD >= 0 else { throw ScriptError("Could not open the output file: \(String(cString: strerror(errno)))") }
            var info = stat()
            guard fstat(outputFD, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
                close(outputFD); throw ScriptError("The output destination must be a regular file.")
            }
        }
        defer { if outputFD >= 0 { close(outputFD) } }
        var fds: [Int32] = [0, 0]
        guard pipe(&fds) == 0 else { throw ScriptError("Could not create the output pipe.") }
        defer { close(fds[0]); close(fds[1]) }
        _ = fcntl(fds[0], F_SETFD, FD_CLOEXEC); _ = fcntl(fds[1], F_SETFD, FD_CLOEXEC)
        _ = fcntl(fds[0], F_SETFL, O_NONBLOCK)
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { throw ScriptError("Could not initialize process actions.") }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else { throw ScriptError("Could not initialize process attributes.") }
        defer { posix_spawnattr_destroy(&attributes) }
        var defaults = sigset_t(); sigemptyset(&defaults)
        for number in [SIGTERM, SIGINT, SIGPIPE, SIGHUP] { sigaddset(&defaults, number) }
        var mask = sigset_t(); sigemptyset(&mask)
        let setup = [
            posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_CLOEXEC_DEFAULT)),
            posix_spawnattr_setpgroup(&attributes, 0), posix_spawnattr_setsigdefault(&attributes, &defaults), posix_spawnattr_setsigmask(&attributes, &mask),
            posix_spawn_file_actions_addchdir(&actions, cwd),
            posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0),
            posix_spawn_file_actions_adddup2(&actions, fds[1], STDOUT_FILENO), posix_spawn_file_actions_adddup2(&actions, fds[1], STDERR_FILENO),
            posix_spawn_file_actions_addclose(&actions, fds[0]), posix_spawn_file_actions_addclose(&actions, fds[1])
        ]
        guard setup.allSatisfy({ $0 == 0 }) else { throw ScriptError("Could not configure the script process.") }
        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        let env = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { argv.forEach { free($0) }; env.forEach { free($0) } }
        var pid: pid_t = 0
        let spawnError = argv.withUnsafeBufferPointer { args in env.withUnsafeBufferPointer { vars in
            posix_spawn(&pid, executable, &actions, &attributes, args.baseAddress!, vars.baseAddress!)
        } }
        guard spawnError == 0 else { throw ScriptError("Could not launch the shell: \(String(cString: strerror(spawnError)))") }
        // Close the parent's writer immediately. Mark it invalid so defer cannot close a reused descriptor.
        close(fds[1]); fds[1] = -1
        let started = ProcessInfo.processInfo.systemUptime
        var result = ScriptResult(), status: Int32 = 0
        var exited = false, eof = false, terminationAt: TimeInterval?
        var bytes = [UInt8](repeating: 0, count: 16_384)
        while true {
            // Limit each drain pass so cancellation and deadlines remain responsive under continuous output.
            for _ in 0..<16 where !eof {
                let count = read(fds[0], &bytes, bytes.count)
                if count > 0 {
                    if outputFD >= 0 {
                        var offset = 0
                        while offset < count {
                            let written = bytes.withUnsafeBytes { write(outputFD, $0.baseAddress!.advanced(by: offset), count - offset) }
                            if written < 0 && errno == EINTR { continue }
                            if written <= 0 { result.failure = "Could not append script output: \(String(cString: strerror(errno)))"; break }
                            offset += written
                        }
                    } else {
                        let retained = min(count, max(0, 65_536 - result.output.count))
                        result.output.append(contentsOf: bytes.prefix(retained))
                        if retained < count { result.truncated = true }
                    }
                } else if count == 0 { eof = true; break }
                else if errno == EINTR { continue }
                else if errno == EAGAIN { break }
                else { result.failure = "Could not read script output."; eof = true; break }
            }
            let now = ProcessInfo.processInfo.systemUptime
            if !exited {
                let waited = waitpid(pid, &status, WNOHANG)
                if waited == pid { exited = true }
                else if waited < 0 && errno != EINTR { exited = true; result.failure = "Could not collect script exit status." }
            }
            if terminationAt == nil {
                if cancelled.snapshot { result.failure = result.failure ?? "Cancelled" }
                else if let timeout, now - started >= timeout { result.failure = result.failure ?? "Timed out" }
                // Noninteractive foreground jobs own their group. Clean up leftover background children, too.
                if result.failure != nil || exited {
                    if kill(-pid, 0) == 0 { _ = kill(-pid, SIGTERM) }
                    terminationAt = now
                }
            }
            if let terminationAt {
                let groupExists = kill(-pid, 0) == 0
                if groupExists && now - terminationAt >= 2 { _ = kill(-pid, SIGKILL) }
                // A deliberately detached child may retain the pipe; never wait indefinitely for its EOF.
                if exited && ((!groupExists && eof) || now - terminationAt >= 2.25) { break }
            }
            var descriptor = pollfd(fd: fds[0], events: Int16(POLLIN), revents: 0)
            if eof { usleep(20_000) } else { _ = poll(&descriptor, 1, 20) }
        }
        let terminatingSignal = status & 0x7f
        if terminatingSignal == 0 { result.exitCode = (status >> 8) & 0xff }
        else { result.signal = terminatingSignal }
        return result
    }
}
