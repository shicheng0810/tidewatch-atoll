// Run from the project root on macOS. Exercise only our newly started process.
// A normal Quit lets the mixer finish. --quit-after is a long emergency limit.
import AppKit
import Foundation

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data(("FAIL: " + reason + "\n").utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 2, ["arm64", "x86_64"].contains(args[1]) else {
    fail("Usage: swift tests/mac_quit.swift arm64|x86_64")
}
let cpu = args[1] == "arm64" ? CPU_TYPE_ARM64 : CPU_TYPE_X86_64
let files = FileManager.default
let verify = Process()
let pipe = Pipe()
verify.executableURL = URL(fileURLWithPath: "/bin/bash")
verify.arguments = ["./Play Tidewatch.command", "--verify"]
verify.standardOutput = pipe
try verify.run()
let preview = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
verify.waitUntilExit()
guard verify.terminationStatus == 0, let path = preview.split(separator: "\n").last else {
    fail("Verify the macOS game ZIP before testing.")
}
let bundle = URL(fileURLWithPath: String(path), isDirectory: true).resolvingSymlinksInPath()
let game = bundle.appendingPathComponent("Contents/MacOS/Tidewatch Atoll")
guard bundle.lastPathComponent == "Tidewatch Atoll.app", files.isExecutableFile(atPath: game.path) else {
    fail("Missing game executable in the verified preview.")
}

let qa = URL(fileURLWithPath: files.currentDirectoryPath).appendingPathComponent("build/qa")
try files.createDirectory(at: qa, withIntermediateDirectories: true)
let home = files.temporaryDirectory.appendingPathComponent("tidewatch-quit-\(UUID().uuidString)")
try files.createDirectory(at: home, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
let trace = home.appendingPathComponent("process.log")
try Data().write(to: trace)
let output = try FileHandle(forWritingTo: trace)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/arch")
process.arguments = [
    "-" + args[1], game.path, "--audio-driver", "Dummy", "--resolution", "960x540",
    "--max-fps", "60", "--quit-after", "1200", "--verbose",
    "--log-file", home.appendingPathComponent("game.log").path,
]
process.currentDirectoryURL = home
process.environment = [
    "HOME": home.path, "CFFIXED_USER_HOME": home.path, "TMPDIR": home.path + "/",
    "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
]
// The game's own log closes before the final resource checks. Keep stderr too.
process.standardOutput = output
process.standardError = output
try process.run()

func verifyExit(_ start: TimeInterval, _ correctCPU: Bool) {
    if process.isRunning {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { verifyExit(start, correctCPU) }
        return
    }
    let elapsed = ProcessInfo.processInfo.systemUptime - start
    output.closeFile()
    let saves = home.appendingPathComponent("Library/Application Support/Godot/app_userdata/Tidewatch Atoll/voyages")
    let isolated = (try? files.contentsOfDirectory(atPath: saves.path).isEmpty) == true
    let report = "Quit \(args[1]) isolated profile \(isolated) elapsed \(elapsed) status \(process.terminationStatus)"
    guard let log = try? String(contentsOf: trace, encoding: .utf8) else { fail("No runtime log.") }
    let target = qa.appendingPathComponent("normal-\(args[1]).log")
    do {
        try (log + "\n" + report + "\n").write(to: target, atomically: true, encoding: .utf8)
    } catch {
        fail("Could not write the test log.")
    }
    let messages = ["ERROR:", "Leaked instance:", "Orphan StringName:", "resources still in use", "ObjectDB instances were leaked"]
    guard process.terminationReason == .exit, process.terminationStatus == 0, isolated, correctCPU,
          elapsed >= 0.40, elapsed < 8, !messages.contains(where: { log.contains($0) }),
          log.contains("Godot Engine v4.7.2."), log.contains("Completed load for: 'res://scenes/main.tscn'"),
          log.contains("Completed load for: 'res://audio/sailing_home.ogg'") else {
        fail(report + ". See " + target.path)
    }
    try? files.removeItem(at: home)
    print("PASS: " + report)
    exit(0)
}

func waitForGame() {
    guard process.isRunning else { fail("The game left before the test could request Quit.") }
    guard let app = NSRunningApplication(processIdentifier: process.processIdentifier),
          app.bundleURL?.resolvingSymlinksInPath() == bundle, app.isFinishedLaunching else {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { waitForGame() }
        return
    }
    app.hide()
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
        let correctCPU = app.executableArchitecture == cpu
        let start = ProcessInfo.processInfo.systemUptime
        guard process.isRunning, !app.isTerminated, app.terminate() else { fail("Quit unavailable.") }
        verifyExit(start, correctCPU)
    }
}

DispatchQueue.main.async { waitForGame() }
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { fail("Timed out waiting for a normal exit.") }
RunLoop.main.run()
