//
//  pSSO_MigrationApp.swift
//  pSSO Migration
//

import SwiftUI

@main
struct pSSO_MigrationApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    
    var body: some Scene {
        Window("\(AppConfig.current.organizationName) SSO Migration", id: "main") {
            ContentView()
                .onAppear { AppLock.lockWindows() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 1100, height: 700)
        .commands {
            if AppLock.isActive {
                // No "Quit pSSO Migration" menu item / Cmd+Q while locked.
                CommandGroup(replacing: .appTermination) { }
            }
        }
    }
}
