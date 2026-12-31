import Foundation
import Darwin

/// Only categorical diagnostics enter UI state; raw client output is never logged or stored.
enum TunnelIssue: String, Sendable {
    case authorization, throttled, network, incompatible
    static func classify(_ text: String) -> TunnelIssue? {
        let value = text.lowercased()
        if value.contains("401") || value.contains("403") || value.contains("unauthorized") || value.contains("forbidden") { return .authorization }
        if value.contains("429") || value.contains("rate limit") { return .throttled }
        if value.contains("unknown flag") || value.contains("unknown command") { return .incompatible }
        if value.contains("connection refused") || value.contains("no such host") || value.contains("network is unreachable") { return .network }
        return nil
    }
    var message: String {
        switch self {
        case .authorization: return "运行密钥或隧道访问权限未通过验证，请检查密钥及 Tunnels Read + Use 权限。"
        case .throttled: return "隧道服务暂时限流，客户端会重试。"
        case .network: return "网络连接暂不可用，客户端正在尝试重连。"
        case .incompatible: return "客户端版本不兼容，请更新官方 tunnel-client。"
        }
    }
}

@MainActor
protocol TunnelChildProcess: AnyObject {
    var isRunning: Bool { get }
    func launch(_ command: TunnelCommand, onExit: @escaping @Sendable (Int32) -> Void,
                onIssue: @escaping @Sendable (TunnelIssue) -> Void) throws
    func terminate()
    func forceKill()
}

@MainActor
final class FoundationTunnelChild: TunnelChildProcess {
    private let state = ProcessState()

    var isRunning: Bool { state.isRunning }

    func launch(_ command: TunnelCommand, onExit: @escaping @Sendable (Int32) -> Void,
                onIssue: @escaping @Sendable (TunnelIssue) -> Void) throws {
        try state.launch(command, onExit: onExit, onIssue: onIssue)
    }

    func terminate() { state.terminate() }
    func forceKill() { state.forceKill() }

    deinit {
        state.dispose()
    }
}

/// Manages a posix_spawn child process in its own process group with single-close pipe lifecycle.
private final class ProcessState: @unchecked Sendable {
    private static let readChunkSize = 4096
    private static let maxLineBufferBytes = 64 * 1024

    private let lock = NSLock()
    private let ioQueue = DispatchQueue(label: "org.classflow.tunnel.child-io", qos: .utility)

    private var launching = false
    private var pid: pid_t?
    private var exited = false
    private var exitNotified = false
    private var readFd: Int32 = -1
    private var readFdClosed = true
    private var readSource: DispatchSourceRead?
    private var procSource: DispatchSourceProcess?
    private var onExit: (@Sendable (Int32) -> Void)?
    private var onIssue: (@Sendable (TunnelIssue) -> Void)?
    private var lineBuffer = Data()

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return pid != nil && !exited
    }

    func launch(_ command: TunnelCommand, onExit: @escaping @Sendable (Int32) -> Void,
                onIssue: @escaping @Sendable (TunnelIssue) -> Void) throws {
        lock.lock()
        guard pid == nil, !launching else {
            lock.unlock()
            throw TunnelError.launchFailed
        }
        launching = true
        lock.unlock()

        var launchSucceeded = false
        defer {
            if !launchSucceeded {
                lock.lock()
                launching = false
                lock.unlock()
            }
        }

        var fds: [Int32] = [-1, -1]
        guard Darwin.pipe(&fds) == 0 else {
            throw TunnelError.launchFailed
        }
        let pipeReadFd = fds[0]
        let pipeWriteFd = fds[1]
        var ownsReadFd = true
        var ownsWriteFd = true
        var nullFd: Int32 = -1
        var ownsNullFd = false

        defer {
            if ownsNullFd && nullFd >= 0 { Darwin.close(nullFd) }
            if ownsWriteFd && pipeWriteFd >= 0 { Darwin.close(pipeWriteFd) }
            if ownsReadFd && pipeReadFd >= 0 { Darwin.close(pipeReadFd) }
        }

        guard Self.setCloseOnExec(pipeReadFd),
              Self.setCloseOnExec(pipeWriteFd),
              Self.setNonBlocking(pipeReadFd) else {
            throw TunnelError.launchFailed
        }

        nullFd = Darwin.open("/dev/null", O_RDONLY | O_CLOEXEC)
        guard nullFd >= 0 else {
            throw TunnelError.launchFailed
        }
        ownsNullFd = true

        var fileActions: posix_spawn_file_actions_t?
        guard posix_spawn_file_actions_init(&fileActions) == 0 else {
            throw TunnelError.launchFailed
        }
        defer { posix_spawn_file_actions_destroy(&fileActions) }

        guard posix_spawn_file_actions_adddup2(&fileActions, nullFd, STDIN_FILENO) == 0,
              posix_spawn_file_actions_adddup2(&fileActions, pipeWriteFd, STDOUT_FILENO) == 0,
              posix_spawn_file_actions_adddup2(&fileActions, pipeWriteFd, STDERR_FILENO) == 0 else {
            throw TunnelError.launchFailed
        }

        var attr: posix_spawnattr_t?
        guard posix_spawnattr_init(&attr) == 0 else {
            throw TunnelError.launchFailed
        }
        defer { posix_spawnattr_destroy(&attr) }

        // Place child in its own process group (pgid == childPid) and prevent leaking parent locks/db fds.
        let spawnFlags = Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)
        guard posix_spawnattr_setflags(&attr, spawnFlags) == 0,
              posix_spawnattr_setpgroup(&attr, 0) == 0 else {
            throw TunnelError.launchFailed
        }

        let executablePath = command.executable.path
        var argvStrings = [executablePath]
        argvStrings.append(contentsOf: command.arguments)
        let envStrings = command.environment.map { "\($0.key)=\($0.value)" }

        var argv: [UnsafeMutablePointer<CChar>?] = []
        argv.reserveCapacity(argvStrings.count + 1)
        var envp: [UnsafeMutablePointer<CChar>?] = []
        envp.reserveCapacity(envStrings.count + 1)
        defer {
            for ptr in argv where ptr != nil { Darwin.free(ptr) }
            for ptr in envp where ptr != nil { Darwin.free(ptr) }
        }

        for arg in argvStrings {
            guard let dup = strdup(arg) else { throw TunnelError.launchFailed }
            argv.append(dup)
        }
        argv.append(nil)

        for entry in envStrings {
            guard let dup = strdup(entry) else { throw TunnelError.launchFailed }
            envp.append(dup)
        }
        envp.append(nil)

        var childPid: pid_t = 0
        let spawnResult = argv.withUnsafeBufferPointer { argvBuf in
            envp.withUnsafeBufferPointer { envpBuf in
                executablePath.withCString { execCStr in
                    posix_spawn(&childPid, execCStr, &fileActions, &attr, argvBuf.baseAddress, envpBuf.baseAddress)
                }
            }
        }

        // Immediately close parent's /dev/null and pipe write end regardless of spawn result.
        Darwin.close(nullFd)
        ownsNullFd = false
        Darwin.close(pipeWriteFd)
        ownsWriteFd = false

        guard spawnResult == 0, childPid > 0 else {
            throw TunnelError.launchFailed
        }

        let readSource = DispatchSource.makeReadSource(fileDescriptor: pipeReadFd, queue: ioQueue)
        let procSource = DispatchSource.makeProcessSource(identifier: childPid, eventMask: .exit, queue: ioQueue)

        // Transfer single-close ownership of pipeReadFd to readSource's cancel handler.
        ownsReadFd = false
        launchSucceeded = true

        lock.lock()
        self.pid = childPid
        self.exited = false
        self.exitNotified = false
        self.readFd = pipeReadFd
        self.readFdClosed = false
        self.onExit = onExit
        self.onIssue = onIssue
        self.lineBuffer.removeAll(keepingCapacity: true)
        self.readSource = readSource
        self.procSource = procSource
        lock.unlock()

        readSource.setEventHandler { [weak self] in
            self?.drainOutput(cancelOnEOF: true)
        }
        // Strongly capture self until cancel runs so readFd is always closed even if owner deallocates early.
        readSource.setCancelHandler { [self] in
            self.closeReadFdOnce()
        }

        procSource.setEventHandler { [weak self] in
            self?.reapIfExited()
        }
        procSource.setCancelHandler { [weak self] in
            self?.clearProcSource()
        }

        readSource.resume()
        procSource.resume()

        // Guard against ultra-short-lived processes that exit before procSource attaches.
        ioQueue.async { [weak self] in
            self?.reapIfExited()
        }
    }

    func terminate() {
        lock.lock()
        if !exited, let pid {
            _ = Darwin.kill(-pid, SIGTERM)
        }
        lock.unlock()
    }

    func forceKill() {
        var readToCancel: DispatchSourceRead?
        lock.lock()
        if !exited, let pid {
            _ = Darwin.kill(-pid, SIGKILL)
        }
        readToCancel = readSource
        readSource = nil
        lock.unlock()
        readToCancel?.cancel()
    }

    func dispose() {
        var procToCancel: DispatchSourceProcess?
        var readToCancel: DispatchSourceRead?
        var exitCallback: (@Sendable (Int32) -> Void)?
        lock.lock()
        procToCancel = procSource
        procSource = nil
        readToCancel = readSource
        readSource = nil
        if !exited {
            exited = true
            exitCallback = onExit
        }
        onExit = nil
        onIssue = nil
        lock.unlock()

        procToCancel?.cancel()
        readToCancel?.cancel()
        exitCallback?(-1)
    }

    private func drainOutput(cancelOnEOF: Bool) {
        var buffer = [UInt8](repeating: 0, count: Self.readChunkSize)
        var shouldCancel = false

        while true {
            lock.lock()
            guard !readFdClosed, readFd >= 0 else {
                lock.unlock()
                return
            }
            let fd = readFd
            lock.unlock()

            let bytesRead = buffer.withUnsafeMutableBytes { rawBuf in
                Darwin.read(fd, rawBuf.baseAddress, rawBuf.count)
            }

            if bytesRead > 0 {
                let chunk = Data(buffer[0..<bytesRead])
                let issues = consumeChunk(chunk)
                if !issues.isEmpty {
                    emitIssues(issues)
                }
                continue
            } else if bytesRead == 0 {
                let issues = flushLineBuffer()
                if !issues.isEmpty {
                    emitIssues(issues)
                }
                shouldCancel = cancelOnEOF
                break
            } else {
                let err = errno
                if err == EINTR {
                    continue
                }
                if err == EAGAIN || err == EWOULDBLOCK {
                    break
                }
                let issues = flushLineBuffer()
                if !issues.isEmpty {
                    emitIssues(issues)
                }
                shouldCancel = cancelOnEOF
                break
            }
        }

        if shouldCancel {
            cancelReadSource()
        }
    }

    private func consumeChunk(_ chunk: Data) -> [TunnelIssue] {
        lock.lock()
        defer { lock.unlock() }
        lineBuffer.append(chunk)
        var issues: [TunnelIssue] = []
        while let newlineIndex = lineBuffer.firstIndex(of: 0x0A) {
            let lineData = lineBuffer[..<newlineIndex]
            lineBuffer.removeSubrange(...newlineIndex)
            let line = String(decoding: lineData, as: UTF8.self)
            if let issue = TunnelIssue.classify(line) {
                issues.append(issue)
            }
        }
        if lineBuffer.count > Self.maxLineBufferBytes {
            let line = String(decoding: lineBuffer, as: UTF8.self)
            lineBuffer.removeAll(keepingCapacity: false)
            if let issue = TunnelIssue.classify(line) {
                issues.append(issue)
            }
        }
        return issues
    }

    private func flushLineBuffer() -> [TunnelIssue] {
        lock.lock()
        defer { lock.unlock() }
        guard !lineBuffer.isEmpty else { return [] }
        let line = String(decoding: lineBuffer, as: UTF8.self)
        lineBuffer.removeAll(keepingCapacity: false)
        if let issue = TunnelIssue.classify(line) {
            return [issue]
        }
        return []
    }

    private func emitIssues(_ issues: [TunnelIssue]) {
        lock.lock()
        let callback = onIssue
        lock.unlock()
        guard let callback else { return }
        for issue in issues {
            callback(issue)
        }
    }

    private func cancelReadSource() {
        lock.lock()
        let source = readSource
        readSource = nil
        lock.unlock()
        source?.cancel()
    }

    private func closeReadFdOnce() {
        lock.lock()
        let fdToClose: Int32
        if !readFdClosed && readFd >= 0 {
            readFdClosed = true
            fdToClose = readFd
            readFd = -1
        } else {
            fdToClose = -1
        }
        readSource = nil
        lock.unlock()

        if fdToClose >= 0 {
            Darwin.close(fdToClose)
        }
    }

    private func clearProcSource() {
        lock.lock()
        procSource = nil
        lock.unlock()
    }

    private func reapIfExited() {
        var targetPid: pid_t?
        var status: Int32 = 0
        var waitResult: pid_t = 0
        var waitErrno: Int32 = 0
        var didReap = false

        lock.lock()
        if !exited, let pid {
            targetPid = pid
            repeat {
                waitResult = waitpid(pid, &status, WNOHANG)
            } while waitResult == -1 && errno == EINTR
            if waitResult == -1 {
                waitErrno = errno
            }
            if waitResult == pid || (waitResult == -1 && waitErrno == ECHILD) {
                exited = true
                didReap = true
            }
        }
        lock.unlock()

        guard didReap, let pid = targetPid else {
            return
        }

        // Drain any remaining buffered pipe output before cancelling readSource and notifying exit.
        drainOutput(cancelOnEOF: false)
        let trailingIssues = flushLineBuffer()
        if !trailingIssues.isEmpty {
            emitIssues(trailingIssues)
        }

        let exitCode: Int32
        if waitResult == pid {
            if Self.wIfExited(status) {
                exitCode = Self.wExitStatus(status)
            } else if Self.wIfSignaled(status) {
                exitCode = 128 + Self.wTermSig(status)
            } else {
                exitCode = status
            }
        } else {
            exitCode = -1
        }

        var procToCancel: DispatchSourceProcess?
        var readToCancel: DispatchSourceRead?
        var exitCallback: (@Sendable (Int32) -> Void)?

        lock.lock()
        if !exitNotified {
            exitNotified = true
            procToCancel = procSource
            procSource = nil
            readToCancel = readSource
            readSource = nil
            exitCallback = onExit
            onExit = nil
            onIssue = nil
        }
        lock.unlock()

        procToCancel?.cancel()
        readToCancel?.cancel()
        if let exitCallback {
            exitCallback(exitCode)
        }
    }

    private static func setCloseOnExec(_ fd: Int32) -> Bool {
        let flags = Darwin.fcntl(fd, F_GETFD)
        guard flags >= 0 else { return false }
        return Darwin.fcntl(fd, F_SETFD, flags | FD_CLOEXEC) == 0
    }

    private static func setNonBlocking(_ fd: Int32) -> Bool {
        let flags = Darwin.fcntl(fd, F_GETFL)
        guard flags >= 0 else { return false }
        return Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0
    }

    // Standard BSD/Darwin wait status decoding (sys/wait.h)
    private static func wStatus(_ status: Int32) -> Int32 { status & 0x7f }
    private static func wIfExited(_ status: Int32) -> Bool { wStatus(status) == 0 }
    private static func wExitStatus(_ status: Int32) -> Int32 { (status >> 8) & 0xff }
    private static func wIfSignaled(_ status: Int32) -> Bool {
        let sig = wStatus(status)
        return sig != 0x7f && sig != 0
    }
    private static func wTermSig(_ status: Int32) -> Int32 { wStatus(status) }
}
