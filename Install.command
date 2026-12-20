#!/usr/bin/swift

import AppKit

let files = FileManager.default
let bundleID = "com.vigeng.inout"
let project = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    .appendingPathComponent("inout.xcodeproj")

struct InstallError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

func destination(in directories: [URL]) throws -> URL {
    var matches: [URL] = []
    for directory in directories where files.fileExists(atPath: directory.path) {
        let entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for app in entries where app.pathExtension.lowercased() == "app" {
            if Bundle(url: app)?.bundleIdentifier == bundleID {
                matches.append(app)
            }
        }
    }
    guard matches.count <= 1 else {
        throw InstallError(message: "The installer found multiple copies of inout. Please keep just one.")
    }
    let target = matches.first ?? directories[0].appendingPathComponent("inout.app")
    if (try? files.destinationOfSymbolicLink(atPath: target.path)) != nil
        || (matches.isEmpty && files.fileExists(atPath: target.path))
    {
        throw InstallError(message: "The installer cannot safely replace \(target.path).")
    }
    return target
}

func run(_ program: String, _ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/\(program)")
    process.arguments = arguments
    let output = Pipe()
    process.standardOutput = output
    process.standardError = output
    try process.run()
    let log = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    if process.terminationStatus != 0 {
        FileHandle.standardError.write(log)
        throw InstallError(message: "\(program) failed.")
    }
}

func quitInout() throws {
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    for app in running { app.terminate() }
    let deadline = Date().addingTimeInterval(10)
    while running.contains(where: { !$0.isTerminated }) {
        guard Date() < deadline else {
            throw InstallError(message: "Inout is still running. Please quit it and try again.")
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
}

func install() throws {
    let arguments = CommandLine.arguments
    let launch = arguments.count == 1
    let directories: [URL]
    if launch {
        directories = [
            files.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
            URL(fileURLWithPath: "/Applications"),
        ]
    } else if arguments.count == 3 && arguments[1] == "--install-only" {
        directories = [URL(fileURLWithPath: arguments[2], isDirectory: true)]
    } else {
        throw InstallError(message: "Run ./Install.command or ./Install.command --install-only DIRECTORY.")
    }

    let target = try destination(in: directories)
    let replacing = files.fileExists(atPath: target.path)
    let folder = target.deletingLastPathComponent()
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    let staging = folder.appendingPathComponent(".inout-install-\(UUID().uuidString)")
    try files.createDirectory(at: staging, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: staging) }
    let built = staging.appendingPathComponent("inout.app")

    print("Xcode is building the macOS app for \(target.path).")
    fflush(stdout)
    try run(
        "xcodebuild",
        [
            "-project", project.path, "-scheme", "inout", "-configuration", "Release",
            "-destination", "platform=macOS", "-quiet", "ONLY_ACTIVE_ARCH=YES",
            "DEVELOPMENT_TEAM=", "CODE_SIGN_IDENTITY=-", "CONFIGURATION_BUILD_DIR=\(staging.path)", "build",
        ])
    try run("codesign", ["--verify", "--strict", "-R=identifier \"\(bundleID)\"", built.path])
    guard try destination(in: directories) == target, files.fileExists(atPath: target.path) == replacing else {
        throw InstallError(message: "The install location changed during the build. Please try again.")
    }
    if launch {
        try quitInout()
    } else if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        .contains(where: { $0.bundleURL?.resolvingSymlinksInPath() == target.resolvingSymlinksInPath() })
    {
        throw InstallError(message: "Please quit the copy at \(target.path) before replacing it.")
    }

    // Both paths share a volume, so the old app stays intact until the swap succeeds.
    let flags = UInt32(replacing ? RENAME_SWAP : RENAME_EXCL)
    guard renamex_np(built.path, target.path, flags) == 0 else {
        throw InstallError(message: "Installation failed at \(target.path). \(String(cString: strerror(errno)))")
    }
    if launch && !NSWorkspace.shared.open(target) {
        if replacing && renamex_np(built.path, target.path, flags) == 0 {
            throw InstallError(message: "macOS could not open inout. The installer restored the previous app.")
        }
        throw InstallError(message: "The installer updated \(target.path), but macOS could not open it.")
    }
    print("Inout is ready at \(target.path).")
}

do {
    try install()
} catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(1)
}
