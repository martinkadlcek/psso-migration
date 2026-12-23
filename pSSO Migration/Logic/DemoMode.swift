//
//  DemoMode.swift
//  pSSO Migration
//
//  Click-through demo of the wizard that never changes the Mac.
//
//      "pSSO Migration.app/Contents/MacOS/pSSO Migration" --demo [--config file.plist]
//
//  or with the environment variable PSSO_DEMO=1.
//
//  The app opens straight into the wizard (no admin check, preflight,
//  launch-at-login or lock), the header shows a "DEMO" badge with a "Next
//  step" button, and every action that would modify the system is simulated.
//  `--config` previews a configuration file; it is ignored outside demo mode.
//
import Foundation

enum DemoMode {
    static let isEnabled: Bool = {
        if CommandLine.arguments.contains("--demo") { return true }
        let env = ProcessInfo.processInfo.environment["PSSO_DEMO"] ?? ""
        return env == "1" || env.lowercased() == "true"
    }()

    static let configPath: String? = {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--config"), index + 1 < args.count else { return nil }
        return args[index + 1]
    }()

    /// Runs `completion` after a short delay to imitate a background action.
    static func simulate(seconds: Double = 1.5, _ completion: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: completion)
    }
}
