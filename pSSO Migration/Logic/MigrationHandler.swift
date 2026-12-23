//
//  MigrationHandler.swift
//  pSSO Migration
//
//  Migration state and the actions that change this Mac: demobilizing the
//  account, leaving Active Directory, reminders and removing the app.
//
import AppKit
import ServiceManagement

struct MigrationStateSnapshot {
    let timestamp: Date
    let companyPortalInstalled: Bool
    let profileInstalled: Bool
    let domainDisconnected: Bool
    let deviceEnrolled: Bool
    let mobileAccount: Bool

    var migrationComplete: Bool {
        companyPortalInstalled && profileInstalled && deviceEnrolled && domainDisconnected && !mobileAccount
    }

    var needsMigration: Bool { !migrationComplete }
}

enum MigrationHandler {
    typealias Completion = (_ success: Bool, _ message: String) -> Void

    // MARK: - State

    static func isPlatformSSOProfileInstalled() -> Bool { SystemStatus.current()?.platformSSOProfileInstalled ?? false }
    static func isDeviceEnrolled() -> Bool { SystemStatus.current()?.entraEnrolled ?? false }
    static func isMobileAccount() -> Bool { SystemStatus.current()?.mobileAccount ?? true }
    static func isDomainDisconnected() -> Bool { SystemStatus.current().map { !$0.adBound } ?? false }

    static func fetchMigrationState(completion: @escaping (MigrationStateSnapshot) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            SystemStatus.clearCache()
            let snapshot = MigrationStateSnapshot(
                timestamp: Date(),
                companyPortalInstalled: PortalChecker.isCompanyPortalInstalled(),
                profileInstalled: isPlatformSSOProfileInstalled(),
                domainDisconnected: isDomainDisconnected(),
                deviceEnrolled: isDeviceEnrolled(),
                mobileAccount: isMobileAccount()
            )
            updateReminder(for: snapshot)
            DispatchQueue.main.async { completion(snapshot) }
        }
    }

    // MARK: - Demobilize

    /// Asks for the user's password, then converts the AD mobile account to a
    /// local one with the bundled psso-demobilize.sh.
    static func demobilizeAccount(completion: @escaping Completion) {
        let alert = NSAlert()
        alert.messageText = localizedString("demobilize_auth_required")
        alert.informativeText = localizedString("demobilize_auth_prompt")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.placeholderString = localizedString("enter_password")
        alert.accessoryView = field
        alert.addButton(withTitle: localizedString("continue_now"))
        alert.addButton(withTitle: localizedString("cancel"))
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else {
            completion(false, localizedString("operation_cancelled"))
            return
        }
        let password = field.stringValue
        guard !password.isEmpty else {
            completion(false, localizedString("password_required"))
            return
        }
        inBackground(completion) { performDemobilization(password: password) }
    }

    private static func performDemobilization(password: String) -> (Bool, String) {
        guard let script = Shell.script("psso-demobilize") else {
            return (false, localizedString("demobilize_script_missing"))
        }
        let result = Shell.run("/usr/bin/sudo",
                               ["-S", "-k", "/bin/bash", script, "--convert", NSUserName()],
                               input: password + "\n")
        AppLog.write("Demobilize: exit=\(result.status) \(result.output)")
        SystemStatus.clearCache()

        if result.succeeded { return (true, localizedString("account_demobilized_success")) }
        let error = result.errorOutput
        if error.contains("Sorry, try again") || error.contains("incorrect password") {
            return (false, localizedString("incorrect_password"))
        }
        if error.contains("is not in the sudoers") || error.contains("not allowed to execute") {
            return (false, localizedString("demobilize_requires_admin"))
        }
        return (false, result.output.isEmpty ? localizedString("demobilization_failed") : result.output)
    }

    // MARK: - Disconnect

    /// Removes the AD binding on this Mac. Needs no domain credentials; the
    /// computer record stays in Active Directory.
    static func disconnectFromDomain(completion: @escaping Completion) {
        inBackground(completion) {
            guard let script = Shell.script("psso-disconnect") else {
                return (false, localizedString("disconnect_script_missing"))
            }
            let result = Shell.runAsAdmin(["/bin/bash", script])
            AppLog.write("Disconnect: exit=\(result.status) \(result.output) \(result.errorOutput)")
            SystemStatus.clearCache()
            guard result.succeeded else { return (false, result.errorOutput) }
            guard isDomainDisconnected() else { return (false, localizedString("disconnect_failed")) }
            return (true, localizedString(isMobileAccount() ? "domain_disconnected_cleanup_warning"
                                                            : "domain_disconnected_success"))
        }
    }

    // MARK: - Finish

    private static let applicationsPrefix = "/Applications/"
    private static var finishing = false
    private static var finishCallbacks: [Completion] = []

    /// Turns off login item and reminder and, when configured, deletes the app.
    /// Main thread only. Concurrent callers share one run.
    static func finishMigration(completion: @escaping Completion) {
        finishCallbacks.append(completion)
        guard !finishing else { return }
        finishing = true
        disableLaunchAtLogin()
        inBackground({ success, message in
            let callbacks = finishCallbacks
            finishCallbacks.removeAll()
            finishing = false
            callbacks.forEach { $0(success, message) }
        }, work: {
            removeReminderAgent()
            return AppConfig.current.removeAppWhenComplete ? removeApp() : (true, "")
        })
    }

    private static func removeApp() -> (Bool, String) {
        let path = Bundle.main.bundlePath
        // Builds run from Xcode or a download folder are left alone.
        guard path.hasPrefix(applicationsPrefix), path.hasSuffix(".app") else {
            AppLog.write("Cleanup: \(path) is outside /Applications, not deleting")
            return (true, localizedString("app_deleted_success"))
        }
        let result = Shell.runAsAdmin(["/bin/rm", "-rf", path])
        guard result.succeeded else { return (false, result.errorOutput) }
        if let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        return (true, localizedString("app_deleted_success"))
    }

    // MARK: - Deadline

    /// Whole days left, or `nil` when no deadline is set or it has passed.
    static func daysUntilDeadline(now: Date = Date()) -> Int? {
        guard let deadline = AppConfig.current.migrationDeadline, deadline > now else { return nil }
        return Calendar.current.dateComponents([.day], from: now, to: deadline).day
    }

    static func lockScreenIfOverdue() {
        guard AppConfig.current.lockScreenAfterDeadline,
              let deadline = AppConfig.current.migrationDeadline, Date() > deadline else { return }
        let source = "tell application \"System Events\" to keystroke \"q\" using {command down, control down}"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error { AppLog.write("Lock screen failed: \(error)") }
    }

    // MARK: - Launch at login

    static func enableLaunchAtLogin() {
        guard AppConfig.current.launchAtLogin, SMAppService.mainApp.status != .enabled else { return }
        do { try SMAppService.mainApp.register() } catch { AppLog.write("Login item: \(error.localizedDescription)") }
    }

    private static func disableLaunchAtLogin() {
        guard SMAppService.mainApp.status == .enabled else { return }
        do { try SMAppService.mainApp.unregister() } catch { AppLog.write("Login item: \(error.localizedDescription)") }
    }

    // MARK: - Reminder

    private static var reminderLabel: String { (Bundle.main.bundleIdentifier ?? "psso-migration") + ".reminder" }
    private static var reminderURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(reminderLabel).plist")
    }

    private static func updateReminder(for snapshot: MigrationStateSnapshot) {
        let hours = AppConfig.current.reminderIntervalHours
        if hours > 0, snapshot.needsMigration, snapshot.mobileAccount || !snapshot.domainDisconnected {
            installReminderAgent(interval: Int(hours * 3600))
        } else {
            removeReminderAgent()
        }
    }

    private static func installReminderAgent(interval: Int) {
        let payload: [String: Any] = [
            "Label": reminderLabel,
            "ProgramArguments": ["/usr/bin/open", Bundle.main.bundlePath],
            "StartInterval": interval,
            "RunAtLoad": false
        ]
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0)
            // Reload only when something changed, so launching the app does
            // not restart the interval each time.
            if (try? Data(contentsOf: reminderURL)) == data { return }
            removeReminderAgent()
            try FileManager.default.createDirectory(at: reminderURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: reminderURL, options: .atomic)
            Shell.run("/bin/launchctl", ["bootstrap", "gui/\(getuid())", reminderURL.path])
        } catch {
            AppLog.write("Reminder: \(error.localizedDescription)")
        }
    }

    private static func removeReminderAgent() {
        guard FileManager.default.fileExists(atPath: reminderURL.path) else { return }
        try? FileManager.default.removeItem(at: reminderURL)
        Shell.run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(reminderLabel)"])
    }

    // MARK: - Helpers

    static func openSystemSettingsProfiles() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preferences.configurationprofiles")!)
    }

    private static func inBackground(_ completion: @escaping Completion, work: @escaping () -> (Bool, String)) {
        DispatchQueue.global(qos: .userInitiated).async {
            let (success, message) = work()
            DispatchQueue.main.async { completion(success, message) }
        }
    }
}
