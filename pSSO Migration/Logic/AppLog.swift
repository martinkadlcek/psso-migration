//
//  AppLog.swift
//  pSSO Migration
//
//  Appends to ~/Library/Logs/pSSO Migration/migration.log.
//  Never pass passwords to this logger.
//
import Foundation

enum AppLog {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/pSSO Migration", isDirectory: true)

    private static let queue = DispatchQueue(label: "psso-migration.log")
    private static let fileURL: URL = {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("migration.log")
    }()

    static func write(_ message: String) {
        let line = Data("\(Date().ISO8601Format()) \(message)\n".utf8)
        queue.async {
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
            } else {
                try? line.write(to: fileURL)
            }
        }
    }
}
