//
//  MDMAgent.swift
//  pSSO Migration
//
//  Optional shortcuts to the MDM client on this Mac. To support another MDM
//  natively, add a case to AppConfig.MDMProvider and handle it here.
//
import AppKit

enum MDMAgent {
    typealias Completion = MigrationHandler.Completion

    private static var agentPath: String? {
        AppConfig.current.mdmAgentPath.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
    }

    static var canOpen: Bool { agentPath != nil }
    static var canSync: Bool { AppConfig.current.mdmProvider == .workspaceone }
    static var canReinstallProfile: Bool { AppConfig.current.mdmProvider == .workspaceone }

    static func open() {
        guard let agentPath else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: agentPath),
                                           configuration: NSWorkspace.OpenConfiguration())
    }

    static func sync(completion: @escaping Completion) {
        guard let agentPath,
              let executable = Bundle(path: agentPath)?.executableURL else {
            completion(false, localizedString("mdm_agent_not_found"))
            return
        }
        let task = Process()
        task.executableURL = executable
        task.arguments = ["--sync"]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()   // keeps running in the background
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                completion(true, localizedString("mdm_sync_success"))
            }
        } catch {
            completion(false, localizedString("failed_trigger_sync") + ": \(error.localizedDescription)")
        }
    }

    static func reinstallProfile(completion: @escaping Completion) {
        guard let script = Shell.script("psso-ws1-reinstall-profile") else {
            completion(false, localizedString("unknown_error"))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Shell.runAsAdmin(["/bin/bash", script])
            AppLog.write("Profile reinstall: exit=\(result.status) \(result.output) \(result.errorOutput)")
            DispatchQueue.main.async { completion(result.succeeded, result.errorOutput) }
        }
    }
}
