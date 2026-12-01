import Darwin
import Foundation

/// Finding and running the Codex CLI, shared by the rough-cut, join and visual runners.
enum CodexCLI {
    /// Apps opened from Finder or `open` get a minimal PATH, and npm installs Codex as a
    /// `#!/usr/bin/env node` script, often under nvm. Look there too, newest Node first.
    static func executableURL(
        environment: [String: String],
        fileManager: FileManager,
        home: URL? = nil
    ) -> URL? {
        let home = home ?? fileManager.homeDirectoryForCurrentUser
        var candidates: [URL] = environment["VIDEO_HQ_CODEX_CLI"].flatMap { $0.isEmpty ? nil : [URL(fileURLWithPath: $0)] } ?? []
        candidates += [
            home.appendingPathComponent(".local/bin/codex"),
            URL(fileURLWithPath: "/opt/homebrew/bin/codex"),
            URL(fileURLWithPath: "/usr/local/bin/codex"),
        ]
        let nvm = home.appendingPathComponent(".nvm/versions/node")
        if let versions = try? fileManager.contentsOfDirectory(atPath: nvm.path) {
            candidates += versions
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { nvm.appendingPathComponent($0).appendingPathComponent("bin/codex") }
        }
        candidates += (environment["PATH"] ?? "")
            .split(separator: ":")
            .map { URL(fileURLWithPath: String($0)).appendingPathComponent("codex") }
        return candidates.first { fileManager.isExecutableFile(atPath: $0.path) }
    }

    /// Puts Codex's own folder first on PATH, since that's where nvm and Homebrew keep the
    /// `node` its script runs with.
    static func environment(for executableURL: URL, base: [String: String]) -> [String: String] {
        var environment = base
        let directories = [executableURL.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        environment["PATH"] = (directories + [base["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"]).joined(separator: ":")
        return environment
    }

    /// The request is often larger than a pipe's 64 KB buffer. If Codex exits before reading
    /// it, the write would raise SIGPIPE and kill Video HQ; with NOSIGPIPE it fails with EPIPE,
    /// which is ignored here so Codex's own exit status and output explain what went wrong.
    static func send(_ data: Data, to pipe: Pipe) {
        let handle = pipe.fileHandleForWriting
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        try? handle.write(contentsOf: data)
        try? handle.close()
    }

    /// The runners read Codex's output to the end on this thread, so the request goes on
    /// another: written here, a full stdin and a full stdout pipe would wait on each other.
    static func sendInBackground(_ data: Data, to pipe: Pipe) {
        DispatchQueue.global(qos: .userInitiated).async { send(data, to: pipe) }
    }
}
