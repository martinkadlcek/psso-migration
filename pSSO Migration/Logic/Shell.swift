//
//  Shell.swift
//  pSSO Migration
//
//  Running command-line tools, bundled scripts and privileged commands.
//
import Foundation

enum Shell {
    struct Result {
        let status: Int32
        let output: String
        let errorOutput: String
        var succeeded: Bool { status == 0 }
    }

    /// Runs a tool and waits for it. `input` is written to stdin, which is how
    /// passwords are passed: never through arguments, files or environment.
    @discardableResult
    static func run(_ path: String, _ arguments: [String] = [], input: String? = nil) -> Result {
        let task = Process()
        let out = Pipe(), err = Pipe()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.standardOutput = out
        task.standardError = err
        let stdin = input.map { _ in Pipe() }
        if let stdin { task.standardInput = stdin } else { task.standardInput = FileHandle.nullDevice }

        do { try task.run() } catch {
            return Result(status: -1, output: "", errorOutput: error.localizedDescription)
        }
        if let stdin, let input {
            try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
            try? stdin.fileHandleForWriting.close()
        }
        // Drain both pipes while the tool runs; waiting first would deadlock
        // once a pipe buffer (64 KB) fills up.
        var errorData = Data()
        let group = DispatchGroup()
        DispatchQueue.global().async(group: group) {
            errorData = err.fileHandleForReading.readDataToEndOfFile()
        }
        let outputData = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        task.waitUntilExit()
        return Result(status: task.terminationStatus, output: text(outputData), errorOutput: text(errorData))
    }

    /// Absolute path of a script bundled in Contents/Resources.
    static func script(_ name: String) -> String? {
        Bundle.main.path(forResource: name, ofType: "sh")
    }

    /// Runs a command as root through the standard macOS authorization prompt.
    static func runAsAdmin(_ arguments: [String]) -> Result {
        let command = arguments.map(quote).joined(separator: " ")
        let source = "do shell script \"\(escapeForAppleScript(command))\" with administrator privileges"
        var error: NSDictionary?
        let value = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String ?? localizedString("unknown_error")
            return Result(status: error[NSAppleScript.errorNumber] as? Int32 ?? 1, output: "", errorOutput: message)
        }
        return Result(status: 0, output: value?.stringValue ?? "", errorOutput: "")
    }

    static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func escapeForAppleScript(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func text(_ data: Data) -> String {
        (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
