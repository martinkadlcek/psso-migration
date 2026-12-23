//
//  AppLock.swift
//  pSSO Migration
//
//  With PreventQuit enabled, keeps the user in the app until the migration is done: the window has no
//  close / minimize / zoom buttons and Cmd+Q, the Quit menu item and Dock
//  "Quit" are refused. The app itself still exits after a successful cleanup
//  through `AppLock.quit()`. Demo mode (see DemoMode.swift) is never locked.
//
import AppKit
import SwiftUI

enum AppLock {
    /// Set right before the app terminates itself on purpose.
    private static var terminationAllowed = false

    static var isActive: Bool { AppConfig.current.preventQuit && !DemoMode.isEnabled }

    /// Terminates the app, bypassing the lock. Use instead of
    /// `NSApplication.shared.terminate` everywhere in the app.
    static func quit() {
        terminationAllowed = true
        NSApplication.shared.terminate(nil)
    }

    static func shouldAllowTermination() -> Bool {
        terminationAllowed || !isActive
    }

    /// Hides the traffic-light buttons and makes the window unclosable.
    /// Safe to call repeatedly; also runs whenever a window becomes key.
    static func lockWindows() {
        guard isActive else { return }
        for window in NSApp.windows {
            window.standardWindowButton(.closeButton)?.isHidden = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.styleMask.remove([.closable, .miniaturizable])
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppLock.lockWindows()
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { _ in AppLock.lockWindows() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        AppLock.shouldAllowTermination() ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !AppLock.isActive
    }
}
