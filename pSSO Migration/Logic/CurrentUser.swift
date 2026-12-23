//
//  CurrentUser.swift
//  pSSO Migration
//
//  Display name and work email of the logged-in user, used to personalize
//  the dialog mockups in the wizard and their captions.
//
import Foundation
import OpenDirectory

enum CurrentUser {
    static let fullName: String = {
        // Demo mode ends up in screenshots, so it never shows the real user.
        if DemoMode.isEnabled { return "Alex Johnson" }
        let name = NSFullUserName().trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? NSUserName() : name
    }()

    /// Email from the local directory record (AD mobile accounts carry it),
    /// otherwise `first.last@<EmailDomain>` derived from the full name.
    static let email: String = directoryEmail() ?? derivedEmail(fullName: fullName, domain: AppConfig.current.emailDomain)

    private static func directoryEmail() -> String? {
        guard !DemoMode.isEnabled,
              let node = try? ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeLocalNodes)),
              let record = try? node.record(withRecordType: kODRecordTypeUsers,
                                            name: NSUserName(),
                                            attributes: [kODAttributeTypeEMailAddress]),
              let values = try? record.values(forAttribute: kODAttributeTypeEMailAddress) as? [String],
              let first = values.first?.trimmingCharacters(in: .whitespacesAndNewlines),
              first.contains("@") else { return nil }
        return first.lowercased()
    }

    static func derivedEmail(fullName: String, domain: String) -> String {
        let local = fullName
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && $0 != "-" })
            .joined(separator: ".")
        return "\(local.isEmpty ? "first.last" : local)@\(domain)"
    }
}
