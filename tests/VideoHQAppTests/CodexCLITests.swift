import XCTest
@testable import VideoHQApp

final class CodexCLITests: XCTestCase {
    func testFindsCodexOnThePathTheAppWasGiven() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("video-hq-codex-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let codex = folder.appendingPathComponent("codex")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: codex)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: codex.path)

        for fixed in ["/opt/homebrew/bin/codex", "/usr/local/bin/codex"]
        where FileManager.default.isExecutableFile(atPath: fixed) {
            throw XCTSkip("\(fixed) is installed here, and it's checked before PATH")
        }
        // Some installs (nvm, npm prefixes) are only reachable through PATH.
        XCTAssertEqual(
            CodexCLI.executableURL(environment: ["PATH": folder.path], fileManager: .default, home: folder)?.path,
            codex.path
        )
        // An empty override isn't the current directory.
        XCTAssertEqual(
            CodexCLI.executableURL(environment: ["PATH": folder.path, "VIDEO_HQ_CODEX_CLI": ""], fileManager: .default, home: folder)?.path,
            codex.path
        )
    }

    func testRunsCodexWithItsOwnFolderFirstOnPath() {
        let codex = URL(fileURLWithPath: "/Users/me/.nvm/versions/node/v26.1.0/bin/codex")
        let environment = CodexCLI.environment(for: codex, base: ["PATH": "/usr/bin:/bin", "HOME": "/Users/me"])
        // npm's codex is `#!/usr/bin/env node`, and nvm keeps node next to it.
        XCTAssertEqual(environment["PATH"]?.split(separator: ":").first, "/Users/me/.nvm/versions/node/v26.1.0/bin")
        XCTAssertEqual(environment["HOME"], "/Users/me")
    }

    func testAnEarlyExitWhileSendingTheRequestDoesNotKillTheApp() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        let input = Pipe()
        process.standardInput = input
        try process.run()
        process.waitUntilExit()
        // Larger than a pipe buffer, to a reader that has already gone: SIGPIPE would end the test run.
        CodexCLI.send(Data(repeating: 0x41, count: 256 * 1024), to: input)
        XCTAssertEqual(process.terminationStatus, 0)
    }
}
