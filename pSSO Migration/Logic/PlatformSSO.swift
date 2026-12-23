//
//  PlatformSSO.swift
//  pSSO Migration
//
//  Wrapper around Apple's /usr/bin/app-sso.
//
import Foundation

enum PlatformSSO {
    /// Makes the "Registration Required" notification appear again. macOS does
    /// not report whether it is visible, so the caller asks the user to look.
    static func requestRegistration(completion: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            Shell.run("/usr/bin/pkill", ["-9", "-f", "AppSSOAgent"])
            Thread.sleep(forTimeInterval: 1)
            for arguments in [["-l"], ["platform", "-r"]] {
                let result = Shell.run("/usr/bin/app-sso", arguments)
                AppLog.write("app-sso \(arguments.joined(separator: " ")): exit=\(result.status)")
            }
            Thread.sleep(forTimeInterval: 2)
            DispatchQueue.main.async(execute: completion)
        }
    }

    /// Unregisters Platform SSO and clears its per-user caches. `completion`
    /// gets an error message, or `nil` on success.
    static func reset(completion: @escaping (String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            Shell.run("/usr/bin/pkill", ["AppSSOAgent"])
            let result = Shell.run("/usr/bin/app-sso", ["platform", "-u"])
            var message: String?
            if result.succeeded {
                let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
                for path in ["Application Support/com.apple.AppSSO",
                             "Application Support/com.apple.AppSSOAgent",
                             "Group Containers/group.com.apple.platform.sso"] {
                    try? FileManager.default.removeItem(at: library.appendingPathComponent(path))
                }
            } else {
                message = result.errorOutput.isEmpty ? result.output : result.errorOutput
                AppLog.write("app-sso platform -u failed: \(message ?? "")")
            }
            SystemStatus.clearCache()
            DispatchQueue.main.async { completion(message) }
        }
    }
}
