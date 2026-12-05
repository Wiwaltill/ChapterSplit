import Darwin
import Foundation

public struct ProcessResult: Sendable {
    public var output: Data
    public var error: Data
}
/// A separate POSIX process group lets cancellation reach helper grandchildren too.
private final class ProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private var pid: pid_t = 0
    private var cancelled = false
    private var active = false
    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
    func launch(_ executable: URL, arguments: [String], stdout: Int32, stderr: Int32) throws -> pid_t {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { throw CancellationError() }
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else {
            throw AppError.message("Could not initialize process")
        }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else {
            throw AppError.message("Could not initialize process")
        }
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, stdout, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, stderr, STDERR_FILENO)
        var mask = sigset_t()
        sigemptyset(&mask)
        posix_spawnattr_setsigmask(&attributes, &mask)
        var defaults = sigset_t()
        sigemptyset(&defaults)
        for signal in [SIGTERM, SIGINT, SIGHUP, SIGPIPE] { sigaddset(&defaults, signal) }
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        posix_spawnattr_setflags(
            &attributes,
            Int16(
                POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK
                    | POSIX_SPAWN_SETSIGDEF))
        posix_spawnattr_setpgroup(&attributes, 0)
        var argv = ([executable.path] + arguments).map { strdup($0) } + [nil]
        var environment = ProcessInfo.processInfo.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argv.forEach { free($0) }
            environment.forEach { free($0) }
        }
        let result = argv.withUnsafeMutableBufferPointer { args in
            environment.withUnsafeMutableBufferPointer { env in
                posix_spawn(&pid, executable.path, &actions, &attributes, args.baseAddress!, env.baseAddress!)
            }
        }
        guard result == 0 else {
            throw AppError.message("\(executable.lastPathComponent): \(String(cString: strerror(result)))")
        }
        active = true
        return pid
    }
    func finish() {
        lock.lock()
        active = false
        lock.unlock()
    }
    func cancel() {
        lock.lock()
        cancelled = true
        if active { kill(-pid, SIGTERM) }
        lock.unlock()
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [self] in
            lock.lock()
            defer { lock.unlock() }
            if active { kill(-pid, SIGKILL) }
        }
    }
}
public enum ProcessRunner {
    public static func run(
        _ executable: URL, _ arguments: [String], onLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> ProcessResult {
        AppLog.write("Starting \(executable.lastPathComponent)")
        let box = ProcessBox()
        return try await withTaskCancellationHandler(
            operation: {
                try await withCheckedThrowingContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async {
                        let out = Pipe()
                        let err = Pipe()
                        let group = DispatchGroup()
                        final class Buffer: @unchecked Sendable { var data = Data() }
                        let stdout = Buffer()
                        let stderr = Buffer()
                        do {
                            let pid = try box.launch(
                                executable, arguments: arguments,
                                stdout: out.fileHandleForWriting.fileDescriptor,
                                stderr: err.fileHandleForWriting.fileDescriptor)
                            try? out.fileHandleForWriting.close()
                            try? err.fileHandleForWriting.close()
                            for (pipe, buffer) in [(out, stdout), (err, stderr)] {
                                group.enter()
                                DispatchQueue.global().async {
                                    var pending = Data()
                                    while true {
                                        let chunk = pipe.fileHandleForReading.availableData
                                        if chunk.isEmpty { break }
                                        buffer.data.append(chunk)
                                        pending.append(chunk)
                                        while let range = pending.firstRange(of: Data([10])) {
                                            let line = pending[..<range.lowerBound]
                                            onLine?(String(decoding: line, as: UTF8.self))
                                            pending.removeSubrange(..<range.upperBound)
                                        }
                                    }
                                    if !pending.isEmpty { onLine?(String(decoding: pending, as: UTF8.self)) }
                                    try? pipe.fileHandleForReading.close()
                                    group.leave()
                                }
                            }
                            var status: Int32 = 0
                            var waited: pid_t
                            repeat { waited = waitpid(pid, &status, 0) } while waited == -1 && errno == EINTR
                            group.wait()
                            box.finish()
                            if box.isCancelled { throw CancellationError() }
                            let exit = status & 0x7f == 0 ? (status >> 8) & 0xff : 128 + (status & 0x7f)
                            AppLog.write(
                                "\(executable.lastPathComponent) exit \(exit): \(String(decoding: stderr.data.suffix(16000), as: UTF8.self))"
                            )
                            guard waited == pid, exit == 0 else {
                                throw AppError.message(
                                    String(decoding: stderr.data.suffix(16000), as: UTF8.self).isEmpty
                                        ? "\(executable.lastPathComponent) failed (\(exit))"
                                        : String(decoding: stderr.data.suffix(16000), as: UTF8.self))
                            }
                            continuation.resume(
                                returning: ProcessResult(output: stdout.data, error: stderr.data))
                        } catch {
                            box.finish()
                            continuation.resume(throwing: error)
                        }
                    }
                }
            }, onCancel: { box.cancel() })
    }
}
