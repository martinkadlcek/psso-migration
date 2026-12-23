import SwiftUI

enum AppScreen {
    case adminCheck
    case preflight
    case validation
    case wizard
}

struct ContentView: View {
    @State private var currentScreen: AppScreen = DemoMode.isEnabled ? .wizard : .adminCheck
    private let selectedLanguage = AppLanguage.current
    @State private var preflightStatus = localizedString("loading_preflight_status")
    @State private var preflightError: String?
    @State private var preflightStarted = false
    @State private var initialSnapshot: MigrationStateSnapshot?
    
    var body: some View {
        Group {
            switch currentScreen {
            case .adminCheck:
                NotAnAdminView(language: selectedLanguage) {
                    // User is admin — proceed to preflight
                    guard !preflightStarted else { return }
                    preflightStarted = true
                    currentScreen = .preflight
                    runPreflight()
                }
                .frame(width: 1100, height: 700)
                .fixedSize()
            case .preflight:
                PreflightLoadingView(
                    message: preflightError ?? preflightStatus,
                    isError: preflightError != nil
                )
                .frame(width: 1100, height: 700)
                .fixedSize()
            case .validation:
                InitialValidationView(
                    language: selectedLanguage,
                    initialSnapshot: initialSnapshot
                ) { snapshot in
                    handleMigrationRequired(with: snapshot)
                }
            case .wizard:
                WizardView(initialSnapshot: initialSnapshot)
                    .frame(width: 1100, height: 700)
                    .fixedSize()
            }
        }
    }
    
    private func runPreflight() {
        preflightStatus = localizedString("loading_preflight_status", language: selectedLanguage)
        let startTime = Date()
        let minimumDisplayTime: TimeInterval = 0.8 // Minimum time to show loading screen
        
        MigrationHandler.fetchMigrationState { snapshot in
            let elapsed = Date().timeIntervalSince(startTime)
            let delay = max(0, minimumDisplayTime - elapsed)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                initialSnapshot = snapshot
                preflightError = nil
                currentScreen = .validation
            }
        }
    }
    
    private func handleMigrationRequired(with snapshot: MigrationStateSnapshot) {
        MigrationHandler.enableLaunchAtLogin()
        MigrationHandler.lockScreenIfOverdue()
        initialSnapshot = snapshot
        currentScreen = .wizard
    }
}

struct PreflightLoadingView: View {
    let message: String
    var isError: Bool
    
    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 24) {
                ProgressView()
                    .scaleEffect(1.6)
                    .tint(.white)
                Text(message)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isError ? .red : .white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                if isError {
                    Button(action: {
                        AppLock.quit()
                    }) {
                        Text(localizedString("close_app"))
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(Color.red.opacity(0.4))
                            .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }
}

// MARK: - Admin Check View
/// Shown immediately on launch. Auto-advances when the user is an admin.
/// If not admin, shows a blocking error with instructions to contact support.
struct NotAnAdminView: View {
    let language: String
    let onAdminConfirmed: () -> Void

    @State private var checked = false
    @State private var isAdmin = false

    var body: some View {
        ZStack {
            AppBackground()

            if !checked {
                // Brief checking spinner — usually invisible
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                    Text(localizedString("checking", language: language))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                }
            } else if isAdmin {
                // Admins never see this — onAdminConfirmed fires immediately
                EmptyView()
            } else {
                // Non-admin blocking screen
                VStack(spacing: 28) {
                    Image(systemName: "lock.shield.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 80, height: 80)
                        .foregroundColor(.orange)

                    VStack(spacing: 12) {
                        Text(localizedString("not_admin_title", language: language))
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)

                        Text(localizedString("not_admin_message", language: language))
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 480)
                    }

                    HStack(spacing: 16) {
                        Button(action: { AppLock.quit() }) {
                            Text(localizedString("close_app", language: language))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.15))
                                .cornerRadius(10)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.3), lineWidth: 1))
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: retryCheck) {
                            Text(localizedString("not_admin_retry", language: language))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 12)
                                .background(Color.orange.opacity(0.7))
                                .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(40)
                .background(Color.black.opacity(0.55))
                .cornerRadius(20)
            }
        }
        .onAppear(perform: runCheck)
    }

    private func runCheck() {
        DispatchQueue.global(qos: .userInitiated).async {
            let admin = isCurrentUserAdmin()
            DispatchQueue.main.async {
                checked = true
                isAdmin = admin
                if admin {
                    onAdminConfirmed()
                }
            }
        }
    }

    private func retryCheck() {
        checked = false
        runCheck()
    }

    /// Returns true when the current user belongs to the local 'admin' group.
    private func isCurrentUserAdmin() -> Bool {
        // Primary: id -Gn lists all group names for the current process user.
        // This handles both local and directory accounts and avoids whitespace-splitting bugs.
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/id")
        task.arguments = ["-Gn"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return output.components(separatedBy: .whitespacesAndNewlines).contains("admin")
        } catch {
            return false
        }
    }
}
