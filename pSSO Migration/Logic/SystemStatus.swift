//
//  SystemStatus.swift
//  pSSO Migration
//
//  State of this Mac as reported by the bundled psso-helper.sh.
//
import Foundation

struct SystemStatus: Codable {
    let platformSSOProfileInstalled: Bool
    let adBound: Bool
    let mobileAccount: Bool
    let entraEnrolled: Bool

    private static let lock = NSLock()
    private static var cached: (status: SystemStatus, date: Date)?
    private static let cacheLifetime: TimeInterval = 5

    /// `nil` when the state could not be determined. Callers must treat that
    /// as "not migrated yet", never as success.
    static func current() -> SystemStatus? {
        lock.lock()
        defer { lock.unlock() }
        if let cached, Date().timeIntervalSince(cached.date) < cacheLifetime { return cached.status }
        guard let script = Shell.script("psso-helper") else {
            AppLog.write("Status: psso-helper.sh is missing from the app bundle")
            return nil
        }
        let result = Shell.run("/bin/bash", [script, "--json"])
        guard let status = try? JSONDecoder().decode(SystemStatus.self, from: Data(result.output.utf8)) else {
            AppLog.write("Status: unreadable helper output (exit \(result.status)) \(result.errorOutput)")
            return nil
        }
        AppLog.write("Status: profile=\(status.platformSSOProfileInstalled) bound=\(status.adBound) mobile=\(status.mobileAccount) enrolled=\(status.entraEnrolled)")
        cached = (status, Date())
        return status
    }

    static func clearCache() {
        lock.lock()
        cached = nil
        lock.unlock()
    }
}
