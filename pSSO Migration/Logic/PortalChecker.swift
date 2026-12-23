//
//  PortalChecker.swift
//  pSSO Migration
//

import Foundation
import AppKit

class PortalChecker {
    static let companyPortalBundleID = "com.microsoft.CompanyPortalMac"
    static let appStoreURL = "macappstore://apps.apple.com/app/company-portal/id719171358"
    
    static func isCompanyPortalInstalled() -> Bool {
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: companyPortalBundleID) != nil
    }
    
    static func openAppStoreForCompanyPortal() {
        if let url = URL(string: appStoreURL) {
            NSWorkspace.shared.open(url)
        }
    }
    
    static func openCompanyPortal() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: companyPortalBundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
