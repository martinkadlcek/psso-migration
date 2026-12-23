//
//  InitialValidationView.swift
//  pSSO Migration
//

import SwiftUI

struct InitialValidationView: View {
    let language: String
    let initialSnapshot: MigrationStateSnapshot?
    @State private var isChecking = true
    @State private var migrationNeeded = true
    @State private var isDeleting = false
    @State private var deleteMessage = ""
    @State private var didUseInitialSnapshot = false
    @State private var autoCleanupTriggered = false
    @State private var cleanupSucceeded = false
    
    var onValidationComplete: (MigrationStateSnapshot) -> Void
    
    var body: some View {
        ZStack {
            AppBackground()
            
            VStack(spacing: 24) {
                Spacer()
                
                if isChecking {
                    // Checking status
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.5)
                            .tint(.white)
                        
                        Text(localizedString("checking_migration_status", language: language))
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white)
                    }
                } else if !migrationNeeded {
                    // Migration already complete - show on white card
                    VStack(spacing: 20) {
                        Image(systemName: "checkmark.circle.fill")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 100, height: 100)
                            .foregroundColor(.green)
                        
                        Text(localizedString("migration_already_complete", language: language))
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                        
                        Text(localizedString("migration_complete_details", language: language))
                            .font(.system(size: 15))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                        
                        if isDeleting {
                            VStack(spacing: 12) {
                                ProgressView()
                                Text(localizedString("deleting_app", language: language))
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                            }
                            .padding(.top, 20)
                        } else if cleanupSucceeded && !AppConfig.current.removeAppWhenComplete {
                            Button(localizedString("close_app", language: language), action: AppLock.quit)
                                .controlSize(.large)
                                .padding(.top, 20)
                        } else if cleanupSucceeded {
                            Text(deleteMessage)
                                .font(.system(size: 14))
                                .foregroundColor(.green)
                                .padding(.top, 20)
                        } else if !deleteMessage.isEmpty {
                            VStack(spacing: 12) {
                                Text(deleteMessage)
                                    .font(.system(size: 14))
                                    .foregroundColor(.red)
                                Button(action: deleteApp) {
                                    HStack {
                                        Image(systemName: "arrow.clockwise")
                                        Text(localizedString("delete_app_now", language: language))
                                    }
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: 300)
                                    .padding(.vertical, 14)
                                    .background(Color.red)
                                    .cornerRadius(10)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            .padding(.top, 20)
                        } else {
                            VStack(spacing: 12) {
                                ProgressView()
                                Text(localizedString("deleting_app", language: language))
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                            }
                            .padding(.top, 20)
                        }
                    }
                    .padding(40)
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: .black.opacity(0.2), radius: 20)
                }
                
                Spacer()
            }
        }
        .frame(width: 1100, height: 700)
        .onAppear {
            if let snapshot = initialSnapshot, !didUseInitialSnapshot {
                didUseInitialSnapshot = true
                apply(snapshot)
            } else {
                checkMigrationStatus()
            }
        }
    }
    
    private func checkMigrationStatus() {
        MigrationHandler.fetchMigrationState { snapshot in
            apply(snapshot)
        }
    }
    
    private func apply(_ snapshot: MigrationStateSnapshot) {
        migrationNeeded = snapshot.needsMigration
        
        if snapshot.needsMigration {
            // Keep showing loading state while transitioning to wizard
            // Small delay to ensure smooth visual transition
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                onValidationComplete(snapshot)
            }
        } else {
            // Only stop checking if migration is complete
            isChecking = false
            if !autoCleanupTriggered {
                deleteApp()
            }
        }
    }
    
    private func deleteApp() {
        autoCleanupTriggered = true
        cleanupSucceeded = false
        isDeleting = true
        
        MigrationHandler.finishMigration { success, message in
            isDeleting = false
            deleteMessage = message
            cleanupSucceeded = success
            
            if success && AppConfig.current.removeAppWhenComplete {
                // Exit after 2 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    AppLock.quit()
                }
            }
        }
    }
}
