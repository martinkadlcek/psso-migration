//
//  AppConfig.swift
//  pSSO Migration
//
//  Every organization-specific setting lives here. Nothing else in the app
//  hard-codes a company name, contact, MDM or colour.
//
//  Values are resolved per key, first match wins:
//    1. Managed preferences (configuration profile pushed by MDM)
//    2. /Library/Preferences/<bundle id>.plist (writable by root only)
//    3. The built-in defaults below
//
//  User-level preferences are ignored on purpose, so a user cannot turn off
//  what the administrator configured. See docs/configuration.md.
//
import Foundation

struct AppConfig: Equatable {
    enum MDMProvider: String {
        /// Any MDM. The app waits for the profile and can open the MDM agent.
        case generic
        /// Adds "Sync" and "Reinstall profile" through Intelligent Hub.
        case workspaceone
    }

    // Branding
    var organizationName = "Your Organization"
    var emailDomain = "example.com"
    var accentColor = "2563EB"
    var logoPath: String?
    var backgroundImagePath: String?

    // Support contacts; an empty value hides the item
    var supportPhone: String?
    var supportEmail: String?
    var supportURL: URL?

    // MDM
    var mdmProvider = MDMProvider.generic
    var mdmName = "your MDM"
    var mdmAgentPath: String?

    // Behaviour
    var migrationDeadline: Date?
    var lockScreenAfterDeadline = false
    var preventQuit = false
    var launchAtLogin = true
    var reminderIntervalHours = 6.0
    var removeAppWhenComplete = true

    init() {}

    /// Builds a configuration from raw preference values. Missing, empty or
    /// invalid values keep their default; each invalid one is reported
    /// through `warn`.
    init(values: [String: Any], warn: (String) -> Void = { _ in }) {
        func string(_ key: String) -> String? {
            guard let raw = values[key] else { return nil }
            guard let text = raw as? String else { warn("\(key): expected a string"); return nil }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            guard let raw = values[key] else { return fallback }
            guard let flag = raw as? Bool else { warn("\(key): expected a boolean"); return fallback }
            return flag
        }
        func path(_ key: String) -> String? {
            guard let value = string(key) else { return nil }
            guard value.hasPrefix("/") else { warn("\(key): expected an absolute path"); return nil }
            return value
        }

        organizationName = string("OrganizationName") ?? organizationName
        emailDomain = string("EmailDomain").map { $0.hasPrefix("@") ? String($0.dropFirst()) : $0 } ?? emailDomain
        if let raw = string("AccentColor") {
            let hex = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
            if hex.count == 6, hex.allSatisfy(\.isHexDigit) {
                accentColor = hex.uppercased()
            } else {
                warn("AccentColor: expected RRGGBB")
            }
        }
        logoPath = path("LogoPath")
        backgroundImagePath = path("BackgroundImagePath")

        supportPhone = string("SupportPhone")
        supportEmail = string("SupportEmail")
        if let raw = string("SupportURL") {
            if let url = URL(string: raw), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil {
                supportURL = url
            } else {
                warn("SupportURL: expected an http(s) URL")
            }
        }

        if let raw = string("MDMProvider") {
            if let provider = MDMProvider(rawValue: raw.lowercased()) {
                mdmProvider = provider
            } else {
                warn("MDMProvider: expected generic or workspaceone")
            }
        }
        if mdmProvider == .workspaceone {
            mdmName = "Workspace ONE"
            mdmAgentPath = "/Applications/Workspace ONE Intelligent Hub.app"
        }
        mdmName = string("MDMName") ?? mdmName
        mdmAgentPath = path("MDMAgentPath") ?? mdmAgentPath

        if let raw = values["MigrationDeadline"] {
            if let date = raw as? Date {
                migrationDeadline = date
            } else if let text = raw as? String, let date = ISO8601DateFormatter().date(from: text) {
                migrationDeadline = date
            } else {
                warn("MigrationDeadline: expected a date such as 2030-01-31T17:00:00Z")
            }
        }
        lockScreenAfterDeadline = bool("LockScreenAfterDeadline", lockScreenAfterDeadline)
        preventQuit = bool("PreventQuit", preventQuit)
        launchAtLogin = bool("LaunchAtLogin", launchAtLogin)
        if let raw = values["ReminderIntervalHours"] {
            // Below 15 minutes the reminder would make the Mac unusable.
            if let hours = (raw as? NSNumber)?.doubleValue, hours == 0 || (0.25...720).contains(hours) {
                reminderIntervalHours = hours
            } else {
                warn("ReminderIntervalHours: expected 0 or 0.25-720")
            }
        }
        removeAppWhenComplete = bool("RemoveAppWhenComplete", removeAppWhenComplete)
    }

    static let keys = [
        "OrganizationName", "EmailDomain", "AccentColor", "LogoPath", "BackgroundImagePath",
        "SupportPhone", "SupportEmail", "SupportURL",
        "MDMProvider", "MDMName", "MDMAgentPath",
        "MigrationDeadline", "LockScreenAfterDeadline", "PreventQuit",
        "LaunchAtLogin", "ReminderIntervalHours", "RemoveAppWhenComplete"
    ]

    /// Fills the {placeholders} used in Localizable.strings.
    func expand(_ text: String, userEmail: @autoclosure () -> String) -> String {
        guard text.contains("{") else { return text }
        var result = text
            .replacingOccurrences(of: "{org}", with: organizationName)
            .replacingOccurrences(of: "{mdm}", with: mdmName)
        if result.contains("{email}") {
            result = result.replacingOccurrences(of: "{email}", with: userEmail())
        }
        return result
    }

    // MARK: - Loading

    static let current: AppConfig = {
        // Demo mode may preview a configuration file before it is deployed.
        if DemoMode.isEnabled, let path = DemoMode.configPath {
            guard let values = NSDictionary(contentsOfFile: path) as? [String: Any] else {
                AppLog.write("Config: cannot read \(path), using defaults")
                return AppConfig()
            }
            return AppConfig(values: values) { AppLog.write("Config: \($0)") }
        }
        let domain = (Bundle.main.bundleIdentifier ?? "io.github.psso-migration") as CFString
        var values: [String: Any] = [:]
        for key in keys {
            if CFPreferencesAppValueIsForced(key as CFString, domain) {
                values[key] = CFPreferencesCopyAppValue(key as CFString, domain)
            } else {
                values[key] = CFPreferencesCopyValue(key as CFString, domain,
                                                     kCFPreferencesAnyUser, kCFPreferencesCurrentHost)
            }
        }
        return AppConfig(values: values) { AppLog.write("Config: \($0)") }
    }()
}
