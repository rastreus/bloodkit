import AppKit

enum Mode {
    case interactive, timed(TimeInterval), profile

    init(arguments: [String]) throws {
        switch arguments.count {
        case 0: self = .interactive
        case 1 where arguments[0] == "--profile": self = .profile
        case 2 where arguments[0] == "--seconds":
            guard let seconds = UInt(arguments[1]) else { throw DemoError("--seconds takes a whole number") }
            self = .timed(TimeInterval(seconds))
        default: throw DemoError("usage: bloodkit [--seconds N | --profile]")
        }
    }
}

struct DemoError: Error {
    let reason: String
    init(_ reason: String) { self.reason = reason }
}

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

do {
    let app = NSApplication.shared
    let delegate: AppDelegate
    switch try Mode(arguments: Array(CommandLine.arguments.dropFirst())) {
    case .profile: exit(try profile())
    case .timed(let seconds): delegate = try AppDelegate(limit: seconds)
    case .interactive: delegate = try AppDelegate(limit: nil)
    }
    app.setActivationPolicy(.regular)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
} catch let error as DemoError {
    printError("bloodkit: \(error.reason)")
    exit(1)
} catch {
    printError("bloodkit: \(error.localizedDescription)")
    exit(1)
}
