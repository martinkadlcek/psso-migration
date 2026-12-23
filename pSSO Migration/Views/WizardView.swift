//
//  WizardView.swift
//  pSSO Migration
//

import SwiftUI
import AppKit

// MARK: - Custom Button Styles
struct PrimaryButtonStyle: ButtonStyle {
    var isEnabled: Bool = true
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                isEnabled ? 
                    AnyShapeStyle(BrandTheme.accentGradient) : 
                    AnyShapeStyle(Color.gray.opacity(0.5))
            )
            .cornerRadius(12)
            .shadow(color: isEnabled ? Color.brandAccent.opacity(0.3) : Color.clear, radius: 8, x: 0, y: 4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: configuration.isPressed)
            .opacity(isEnabled ? 1.0 : 0.6)
    }
}

enum MigrationStep: Int, CaseIterable {
    case welcome
    case checkPortal
    case waitForProfile  // Wait for the MDM to push the Platform SSO profile
    case enrollDevice    // Enroll into Entra ID using the profile
    case demobilize
    case disconnect
    case complete
    
    func title(language: String) -> String {
        switch self {
        case .welcome: return localizedString("welcome_title", language: language)
        case .checkPortal: return localizedString("check_portal_title", language: language)
        case .waitForProfile: return localizedString("wait_for_profile", language: language)
        case .enrollDevice: return localizedString("enroll_device_title", language: language)
        case .demobilize: return localizedString("demobilize_account", language: language)
        case .disconnect: return localizedString("disconnect_domain", language: language)
        case .complete: return localizedString("migration_complete", language: language)
        }
    }
}

enum MessageType {
    case info
    case success
    case warning
    case error
    
    var icon: String {
        switch self {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        }
    }
    
    var color: Color {
        switch self {
        case .info: return .blue
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
    
    var backgroundColor: Color {
        switch self {
        case .info: return Color.blue.opacity(0.08)
        case .success: return Color.green.opacity(0.08)
        case .warning: return Color.orange.opacity(0.08)
        case .error: return Color.red.opacity(0.08)
        }
    }
}

struct WizardView: View {
    let initialSnapshot: MigrationStateSnapshot?
    
    init(initialSnapshot: MigrationStateSnapshot? = nil) {
        self.initialSnapshot = initialSnapshot
    }
    
    @State private var currentStep: MigrationStep = .welcome
    @State private var selectedLanguage = AppLanguage.current
    @State private var portalInstalled = false
    @State private var profileInstalled = false
    @State private var deviceEnrolled = false
    @State private var domainDisconnected = false
    @State private var isMobileAccount = true
    @State private var showResetConfirmation = false
    @State private var didAutoResetCheck = false
    @State private var didApplyInitialSnapshot = false
    
    var body: some View {
        GeometryReader { geometry in
            let horizontalPadding: CGFloat = 24
            let topPadding: CGFloat = 12
            let bottomPadding: CGFloat = 24
            let availableWidth = geometry.size.width - (horizontalPadding * 2)
            let availableHeight = geometry.size.height - (topPadding + bottomPadding)
            let cardWidth = min(max(availableWidth, 960), 1180)
            let cardHeight = min(max(availableHeight, 640), 780)
            
            let cardView = VStack(spacing: 0) {
                // Header with logo and language selector
                HeaderView(
                    selectedLanguage: $selectedLanguage,
                    onReset: { showResetConfirmation = true },
                    onDemoNextStep: demoNextStepHandler
                )
                
                // Progress bar
                ProgressBarView(language: selectedLanguage, currentStep: currentStep)
                
                // Main content area - takes available space
                ZStack {
                    Color.white
                    
                    Group {
                        switch currentStep {
                        case .welcome:
                            WelcomeView(language: selectedLanguage, nextAction: { currentStep = .checkPortal })
                        case .checkPortal:
                            CheckPortalView(
                                language: selectedLanguage,
                                portalInstalled: $portalInstalled,
                                nextAction: { currentStep = .waitForProfile }
                            )
                        case .waitForProfile:
                            WaitForProfileView(
                                language: selectedLanguage,
                                profileInstalled: $profileInstalled,
                                nextAction: { currentStep = .enrollDevice }
                            )
                        case .enrollDevice:
                            EnrollDeviceView(
                                language: selectedLanguage,
                                deviceEnrolled: $deviceEnrolled,
                                nextAction: { currentStep = .demobilize }
                            )
                        case .demobilize:
                            DemobilizeView(language: selectedLanguage, isMobileAccount: $isMobileAccount, nextAction: { currentStep = .disconnect })
                        case .disconnect:
                            DisconnectView(
                                language: selectedLanguage,
                                domainDisconnected: $domainDisconnected,
                                nextAction: { currentStep = .complete }
                            )
                        case .complete:
                            CompleteView(language: selectedLanguage)
                        }
                    }
                    .padding(24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                
                // Footer with support link
                FooterView(language: selectedLanguage)
            }
            .frame(width: cardWidth, height: cardHeight, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.3), radius: 35, x: 0, y: 24)
            
            ZStack {
                AppBackground()
                
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        cardView
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
                .padding(.horizontal, horizontalPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        .frame(minWidth: 1040, minHeight: 720)
        .onAppear {
            applyInitialSnapshotIfNeeded()
            performAutoResetIfNeeded()
        }
        .alert("Reset Progress", isPresented: $showResetConfirmation) {
            Button("Reset", role: .destructive) {
                resetProgress()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This will restart the wizard and re-run all checks.")
        }
    }
    
    private var demoNextStepHandler: (() -> Void)? {
        DemoMode.isEnabled ? { demoAdvanceStep() } : nil
    }
    
    /// Demo mode only: jump to the next step regardless of real preconditions.
    private func demoAdvanceStep() {
        guard DemoMode.isEnabled else { return }
        portalInstalled = true
        profileInstalled = true
        deviceEnrolled = true
        let allSteps = MigrationStep.allCases
        if let currentIndex = allSteps.firstIndex(of: currentStep),
           currentIndex < allSteps.count - 1 {
            currentStep = allSteps[currentIndex + 1]
        }
    }
    
    private func applyInitialSnapshotIfNeeded() {
        guard !didApplyInitialSnapshot, let snapshot = initialSnapshot else { return }
        didApplyInitialSnapshot = true
        portalInstalled = snapshot.companyPortalInstalled
        profileInstalled = snapshot.profileInstalled
        deviceEnrolled = snapshot.deviceEnrolled
        domainDisconnected = snapshot.domainDisconnected
        isMobileAccount = snapshot.mobileAccount
        currentStep = determineStartingStep(from: snapshot)
    }
    
    private func determineStartingStep(from snapshot: MigrationStateSnapshot) -> MigrationStep {
        if !snapshot.companyPortalInstalled { return .checkPortal }
        if !snapshot.profileInstalled { return .waitForProfile }
        if !snapshot.deviceEnrolled { return .enrollDevice }
        if snapshot.mobileAccount { return .demobilize }
        if !snapshot.domainDisconnected { return .disconnect }
        return .complete
    }
    
    private func performAutoResetIfNeeded() {
        guard !didAutoResetCheck, !DemoMode.isEnabled else { return }
        didAutoResetCheck = true
        SystemStatus.clearCache()
        DispatchQueue.global(qos: .background).async {
            let adBound = !MigrationHandler.isDomainDisconnected()
            let mobileAccount = MigrationHandler.isMobileAccount()
            if adBound && mobileAccount {
                DispatchQueue.main.async {
                    resetProgress()
                }
            }
        }
    }

    private func resetProgress() {
        portalInstalled = false
        profileInstalled = false
        deviceEnrolled = false
        domainDisconnected = false
        isMobileAccount = true
        currentStep = .welcome
        SystemStatus.clearCache()
    }
}

// MARK: - Header View
struct HeaderView: View {
    @Binding var selectedLanguage: String
    var onReset: (() -> Void)? = nil
    /// Present only in demo mode (see DemoMode.swift).
    var onDemoNextStep: (() -> Void)? = nil
    
    var body: some View {
        HStack {
            HStack(spacing: 12) {
                BrandLogo()
                
                if onDemoNextStep != nil {
                    Text("DEMO")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1)
                        .foregroundColor(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.yellow)
                        .cornerRadius(6)
                }
            }
            
            Spacer()
            
            HStack(spacing: 12) {
                if let onDemoNextStep {
                    Button(action: onDemoNextStep) {
                        HStack(spacing: 6) {
                            Text("Next step")
                            Image(systemName: "forward.fill")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.yellow)
                        .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                if let onReset {
                    Button(action: onReset) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.counterclockwise")
                            Text("Reset")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.15))
                        .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                LanguageSelector(selectedLanguage: $selectedLanguage)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.95))
    }
}

// MARK: - Progress Bar View
struct ProgressBarView: View {
    let language: String
    let currentStep: MigrationStep
    
    var body: some View {
        VStack(spacing: 10) {
            // Step indicators with icons
            HStack(spacing: 6) {
                ForEach(MigrationStep.allCases, id: \.self) { step in
                    VStack(spacing: 3) {
                        ZStack {
                            Circle()
                                .fill(step.rawValue <= currentStep.rawValue ? AnyShapeStyle(BrandTheme.accentGradient) : AnyShapeStyle(Color.gray.opacity(0.3)))
                                .frame(width: 30, height: 30)
                            
                            Image(systemName: stepIcon(for: step))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                        }
                        
                        Text(stepTitle(for: step, language: language))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(step.rawValue <= currentStep.rawValue ? .white : .gray.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .frame(width: 65)
                            .lineLimit(1)
                    }
                }
            }
            
            // Progress bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 5)
                    
                    RoundedRectangle(cornerRadius: 3)
                        .fill(BrandTheme.accentGradient)
                        .frame(width: geometry.size.width * progressFraction, height: 5)
                        .animation(.easeInOut(duration: 0.5), value: progressFraction)
                }
            }
            .frame(height: 5)
            
            Text("\(localizedString("step", language: language)) \(currentStep.rawValue + 1) \(localizedString("of", language: language)) 7")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.05))
    }
    
    private var progressFraction: CGFloat {
        let totalSteps = MigrationStep.allCases.count
        return CGFloat(currentStep.rawValue + 1) / CGFloat(totalSteps)
    }
    
    private func stepIcon(for step: MigrationStep) -> String {
        switch step {
        case .welcome: return "hand.wave"
        case .checkPortal: return "checkmark.circle"
        case .waitForProfile: return "clock"
        case .enrollDevice: return "person.badge.plus"
        case .demobilize: return "person.2.slash"
        case .disconnect: return "wifi.slash"
        case .complete: return "checkmark.seal"
        }
    }
    
    private func stepTitle(for step: MigrationStep, language: String) -> String {
        switch step {
        case .welcome: return localizedString("welcome_short", language: language)
        case .checkPortal: return localizedString("portal_short", language: language)
        case .waitForProfile: return localizedString("profile_short", language: language)
        case .enrollDevice: return localizedString("enroll_short", language: language)
        case .demobilize: return localizedString("demobilize_short", language: language)
        case .disconnect: return localizedString("disconnect_short", language: language)
        case .complete: return localizedString("complete_short", language: language)
        }
    }
}

// MARK: - Footer View
/// Support contacts and deadline. Unset items are left out.
struct FooterView: View {
    let language: String

    private struct Contact: Identifiable {
        let icon: String
        let text: String
        let url: URL?
        var id: String { icon }
    }

    private var contacts: [Contact] {
        let config = AppConfig.current
        var items: [Contact] = []
        if let phone = config.supportPhone {
            items.append(Contact(icon: "phone.fill", text: phone, url: nil))
        }
        if let email = config.supportEmail {
            items.append(Contact(icon: "envelope.fill", text: email, url: URL(string: "mailto:\(email)")))
        }
        if let url = config.supportURL {
            items.append(Contact(icon: "globe", text: url.host ?? url.absoluteString, url: url))
        }
        return items
    }

    private var deadlineText: String? {
        guard let days = MigrationHandler.daysUntilDeadline(), days <= 30 else { return nil }
        return String(format: localizedString("deadline_warning", language: language), days)
    }

    var body: some View {
        if !contacts.isEmpty || deadlineText != nil {
            VStack(spacing: 8) {
                if !contacts.isEmpty {
                    HStack(spacing: 32) {
                        ForEach(contacts) { contact in
                            if let url = contact.url {
                                Button { NSWorkspace.shared.open(url) } label: { label(contact).underline() }
                                    .buttonStyle(.plain)
                            } else {
                                label(contact)
                            }
                        }
                    }
                }
                if let deadlineText {
                    Text(deadlineText)
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.95))
        }
    }

    private func label(_ contact: Contact) -> some View {
        Label(contact.text, systemImage: contact.icon)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.white)
    }
}

// MARK: - Two Column Layout
/// Two-column step layout. The left column scrolls; the optional `footer`
/// is pinned under it and never scrolls away, so a step's call-to-action
/// buttons stay visible no matter how long the instructions are.
struct TwoColumnLayout<LeftContent: View, RightContent: View, Footer: View>: View {
    let leftContent: LeftContent
    let rightContent: RightContent
    let footer: Footer?
    
    init(@ViewBuilder left: () -> LeftContent,
         @ViewBuilder right: () -> RightContent,
         @ViewBuilder footer: () -> Footer) {
        self.leftContent = left()
        self.rightContent = right()
        self.footer = footer()
    }
    
    init(@ViewBuilder left: () -> LeftContent,
         @ViewBuilder right: () -> RightContent) where Footer == EmptyView {
        self.leftContent = left()
        self.rightContent = right()
        self.footer = nil
    }
    
    var body: some View {
        GeometryReader { geometry in
            let dividerWidth: CGFloat = 1
            let contentWidth = max(geometry.size.width - dividerWidth, 0)
            let columnWidth = contentWidth / 2
            
            HStack(spacing: 0) {
                // Left column - Instructions (scrollable) + pinned call to action
                VStack(spacing: 0) {
                    ScrollView(showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 0) {
                            leftContent
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
                    
                    if let footer = footer {
                        Rectangle()
                            .fill(Color.black.opacity(0.06))
                            .frame(height: 1)
                        VStack(spacing: 10) {
                            footer
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .background(Color.white)
                    }
                }
                .frame(width: columnWidth)
                .background(Color.white)
                
                Rectangle()
                    .fill(Color.black.opacity(0.05))
                    .frame(width: dividerWidth)
                    .allowsHitTesting(false)
                
                // Right column - Visual guide (centered, scrolls when taller
                // than the column)
                ScrollView(showsIndicators: false) {
                    VStack {
                        Spacer(minLength: 0)
                        rightContent
                            .padding(.horizontal, 20)
                        Spacer(minLength: 0)
                    }
                    .frame(width: columnWidth)
                    .frame(minHeight: geometry.size.height - 40)
                    .padding(.vertical, 20)
                }
                .frame(width: columnWidth)
                .background(Color.brandBackground)
            }
        }
    }
}

/// Primary call-to-action button used in the pinned footer of every step.
/// Always rendered; greyed out (not hidden) while its precondition is unmet
/// so users can see what comes next.
struct PrimaryCTAButton: View {
    let title: String
    var icon: String? = nil
    var enabled: Bool = true
    var busy: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy {
                    ProgressView()
                        .scaleEffect(0.8)
                        .frame(width: 20, height: 20)
                } else if let icon = icon {
                    Image(systemName: icon)
                }
                Text(title)
                if icon == nil && !busy {
                    Image(systemName: "arrow.right")
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(enabled ? Color.brandAccent : Color.disabledFill)
            .cornerRadius(10)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!enabled)
        .keyboardShortcut(.return, modifiers: [])
        .animation(.easeInOut(duration: 0.2), value: enabled)
    }
}

// MARK: - Welcome View
struct WelcomeView: View {
    let language: String
    let nextAction: () -> Void
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 12) {
                    Text(localizedString("welcome_title", language: language))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text(localizedString("welcome_overview", language: language))
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    VStack(alignment: .leading, spacing: 16) {
                        InfoRow(icon: "clock", text: localizedString("estimated_time", language: language))
                        InfoRow(icon: "shield.checkered", text: localizedString("why_migrate", language: language))
                    }
                    
                    Divider()
                    
                    Text(localizedString("steps_overview", language: language))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.black)
                    
                    VStack(alignment: .leading, spacing: 10) {
                        StepRow(number: "1", text: localizedString("step1", language: language))
                        StepRow(number: "2", text: localizedString("step2", language: language))
                        StepRow(number: "3", text: localizedString("step3", language: language))
                        StepRow(number: "4", text: localizedString("step4", language: language))
                        StepRow(number: "5", text: localizedString("step5", language: language))
                    }
                }
            },
            right: {
                StepIllustration(step: .welcome, language: language,
                                 caption: localizedString("migration_visual_guide", language: language)) {
                    VStack(spacing: 16) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .foregroundColor(Color.brandAccent)
                        
                        Text(localizedString("migration_visual_guide", language: language))
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                Button(action: nextAction) {
                    HStack {
                        Text(localizedString("start_migration", language: language))
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.return, modifiers: [])
            }
        )
    }
}

// MARK: - Check Portal View
struct CheckPortalView: View {
    let language: String
    @Binding var portalInstalled: Bool
    let nextAction: () -> Void
    
    @State private var isChecking = false
    @State private var autoCheckDone = false
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 12) {
                    Text(localizedString("check_portal_title", language: language))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text(localizedString("check_portal_description", language: language))
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    // Status indicator
                    HStack(spacing: 12) {
                        if isChecking {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: portalInstalled ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .resizable()
                                .frame(width: 24, height: 24)
                                .foregroundColor(portalInstalled ? Color.brandAccent : .red)
                        }
                        
                        Text(isChecking ? localizedString("checking", language: language) :
                             (portalInstalled ? localizedString("portal_installed", language: language) :
                              localizedString("portal_not_installed", language: language)))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.black)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.brandBackground)
                    .cornerRadius(8)
                    
                    if !portalInstalled && autoCheckDone {
                        Text(localizedString("install_portal_instructions", language: language))
                            .font(.system(size: 14))
                            .foregroundColor(.black)
                            .fixedSize(horizontal: false, vertical: true)
                        
                        Button(action: {
                            PortalChecker.openAppStoreForCompanyPortal()
                        }) {
                            HStack {
                                Image(systemName: "arrow.down.circle")
                                Text(localizedString("install_portal", language: language))
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.brandAccent)
                            .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        Button(action: {
                            checkPortalStatus()
                        }) {
                            HStack {
                                Image(systemName: "arrow.clockwise")
                                Text(localizedString("recheck", language: language))
                            }
                            .font(.headline)
                            .foregroundColor(Color.brandAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white)
                            .cornerRadius(10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.brandAccent, lineWidth: 2)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            },
            right: {
                StepIllustration(step: .checkPortal, language: language,
                                 caption: localizedString("portal_visual_guide", language: language)) {
                    VStack(spacing: 16) {
                        Image(systemName: "app.badge.checkmark")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .foregroundColor(portalInstalled ? Color.brandAccent : .gray)
                        
                        Text(localizedString("portal_visual_guide", language: language))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                PrimaryCTAButton(title: localizedString("next", language: language),
                                 enabled: portalInstalled,
                                 action: nextAction)
            }
        )
        .onAppear {
            checkPortalStatus()
        }
    }
    
    private func checkPortalStatus() {
        isChecking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            portalInstalled = PortalChecker.isCompanyPortalInstalled()
            isChecking = false
            autoCheckDone = true
        }
    }
}

// MARK: - Wait For Profile View
struct WaitForProfileView: View {
    let language: String
    @Binding var profileInstalled: Bool
    let nextAction: () -> Void
    
    @State private var isChecking = false
    @State private var checkCount = 0
    @State private var isSyncing = false
    @State private var isRequestingProfile = false
    @State private var automationMessage = ""
    @State private var showAutomationMessage = false
    @State private var automationMessageType: MessageType = .info
    @State private var autoAdvanceCountdown = 5
    @State private var showSuccessAnimation = false
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 16) {
                    Text(localizedString("wait_for_profile", language: language))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text(localizedString("wait_for_profile_description", language: language))
                        .font(.system(size: 14))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    // How the profile arrives
                    VStack(alignment: .leading, spacing: 8) {
                        InfoRow(icon: "cloud.fill", text: localizedString("mdm_info", language: language))
                        InfoRow(icon: "checkmark.shield", text: localizedString("profile_auto_push", language: language))
                        InfoRow(icon: "clock", text: localizedString("profile_push_time", language: language))
                    }
                    
                    Divider()
                    
                    // Status indicator with animation
                    HStack(spacing: 12) {
                        if isChecking {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: profileInstalled ? "checkmark.circle.fill" : "clock.fill")
                                .resizable()
                                .frame(width: 22, height: 22)
                                .foregroundColor(profileInstalled ? .green : .orange)
                                .scaleEffect(showSuccessAnimation ? 1.2 : 1.0)
                                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: showSuccessAnimation)
                        }
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isChecking ? localizedString("checking", language: language) :
                                 (profileInstalled ? localizedString("profile_installed", language: language) :
                                  localizedString("profile_pending", language: language)))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.black)
                            
                            if profileInstalled && autoAdvanceCountdown > 0 {
                                Text(String(format: localizedString("auto_advance_in", language: language), autoAdvanceCountdown))
                                    .font(.system(size: 11))
                                    .foregroundColor(.green)
                            } else if checkCount > 0 && !profileInstalled {
                                Text(String(format: localizedString("check_count", language: language), checkCount))
                                    .font(.system(size: 11))
                                    .foregroundColor(.gray)
                            }
                        }
                        
                        Spacer()
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(profileInstalled ? Color.green.opacity(0.1) : Color.brandBackground)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(profileInstalled ? Color.green : Color.clear, lineWidth: 2)
                    )
                    
                    // Automation status message (sync/reinstall)
                    if showAutomationMessage && !automationMessage.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: automationMessageType.icon)
                                .font(.system(size: 14))
                                .foregroundColor(automationMessageType.color)
                            Text(automationMessage)
                                .font(.system(size: 12))
                                .foregroundColor(.black)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(automationMessageType.backgroundColor)
                        .cornerRadius(6)
                    }
                    
                    if !profileInstalled {
                        // Helpful tips while waiting (more compact)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(localizedString("helpful_tips", language: language))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.black)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                TipRow(icon: "wifi", text: localizedString("tip_ensure_network", language: language))
                                if MDMAgent.canSync {
                                    TipRow(icon: "arrow.triangle.2.circlepath", text: localizedString("tip_force_sync", language: language))
                                }
                                TipRow(icon: "clock", text: localizedString("tip_usually_takes", language: language))
                            }
                        }
                        .padding(10)
                        .background(Color.blue.opacity(0.05))
                        .cornerRadius(6)
                        
                        // Action buttons (more compact spacing)
                        VStack(spacing: 8) {
                            if MDMAgent.canSync {
                                // Ask the MDM agent to sync now
                                Button(action: triggerSync) {
                                    HStack {
                                        if isSyncing {
                                            ProgressView()
                                                .scaleEffect(0.7)
                                                .frame(width: 20, height: 20)
                                        } else {
                                            Image(systemName: "arrow.triangle.2.circlepath")
                                        }
                                        Text(localizedString("force_mdm_sync", language: language))
                                    }
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(isSyncing ? Color.gray : Color.brandAccent)
                                    .cornerRadius(8)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(isSyncing)
                            }

                            if MDMAgent.canReinstallProfile {
                                // Ask the MDM agent to install the profile again
                                Button(action: requestProfileReinstall) {
                                    HStack {
                                        if isRequestingProfile {
                                            ProgressView()
                                                .scaleEffect(0.7)
                                                .frame(width: 20, height: 20)
                                        } else {
                                            Image(systemName: "arrow.counterclockwise.circle")
                                        }
                                        Text(localizedString("reinstall_profile", language: language))
                                    }
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(isRequestingProfile ? Color.gray : Color.orange)
                                    .cornerRadius(8)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(isRequestingProfile)
                            }

                            if MDMAgent.canOpen && !MDMAgent.canSync {
                                Button(action: MDMAgent.open) {
                                    HStack {
                                        Image(systemName: "arrow.up.forward.app")
                                        Text(localizedString("open_mdm_agent", language: language))
                                    }
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.brandAccent)
                                    .cornerRadius(8)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }

                            // Check Profile Status button
                            Button(action: checkProfileStatus) {
                                HStack {
                                    Image(systemName: "arrow.clockwise")
                                    Text(localizedString("check_profile", language: language))
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Color.brandAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.white)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.brandAccent, lineWidth: 2)
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            // Open System Settings button (smaller)
                            Button(action: {
                                MigrationHandler.openSystemSettingsProfiles()
                            }) {
                                HStack {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 12))
                                    Text(localizedString("open_system_settings", language: language))
                                }
                                .font(.system(size: 13))
                                .foregroundColor(Color.brandAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.white)
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    
                }
            },
            right: {
                StepIllustration(step: .waitForProfile, language: language,
                                 caption: localizedString("profile_visual_guide", language: language)) {
                    VStack(spacing: 24) {
                        // Cloud with the profile state
                        ZStack {
                            Image(systemName: "cloud.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 160, height: 160)
                                .foregroundColor(Color.gray.opacity(0.3))
                            
                            Image(systemName: profileInstalled ? "checkmark.seal.fill" : "arrow.down.circle.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 90, height: 90)
                                .foregroundColor(profileInstalled ? Color.brandAccent : Color.orange)
                        }
                        
                        Text(localizedString("profile_visual_guide", language: language))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                PrimaryCTAButton(title: localizedString("continue_now", language: language),
                                 enabled: profileInstalled) {
                    autoAdvanceCountdown = 0 // Stop countdown
                    nextAction()
                }
            }
        )
        .onAppear {
            checkProfileStatus()
            // Auto-check every 10 seconds
            Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { _ in
                if !profileInstalled {
                    checkProfileStatus()
                }
            }
        }
    }
    
    private func checkProfileStatus() {
        isChecking = true
        checkCount += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let wasInstalled = profileInstalled
            profileInstalled = MigrationHandler.isPlatformSSOProfileInstalled()
            isChecking = false
            
            // Trigger success animation and countdown if profile just became available
            if profileInstalled && !wasInstalled {
                showSuccessAnimation = true
                startAutoAdvanceCountdown()
                
                // Reset animation after a moment
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showSuccessAnimation = false
                }
            }
        }
    }
    
    private func startAutoAdvanceCountdown() {
        autoAdvanceCountdown = 5
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            if autoAdvanceCountdown > 0 {
                autoAdvanceCountdown -= 1
            } else {
                timer.invalidate()
                nextAction()
            }
        }
    }
    
    private func triggerSync() {
        isSyncing = true
        automationMessageType = .info
        automationMessage = localizedString("message_syncing_mdm", language: language)
        showAutomationMessage = true
        
        if DemoMode.isEnabled {
            DemoMode.simulate {
                isSyncing = false
                automationMessageType = .success
                automationMessage = "Demo: MDM sync simulated."
            }
            return
        }
        
        MDMAgent.sync { success, message in
            isSyncing = false
            automationMessage = message
            automationMessageType = success ? .success : .error
            showAutomationMessage = true
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                showAutomationMessage = false
            }
            
            if success {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    checkProfileStatus()
                }
            }
        }
    }
    
    private func requestProfileReinstall() {
        guard !isRequestingProfile else { return }
        isRequestingProfile = true
        automationMessageType = .info
        automationMessage = localizedString("message_requesting_profile_reinstall", language: language)
        showAutomationMessage = true
        
        if DemoMode.isEnabled {
            DemoMode.simulate {
                isRequestingProfile = false
                automationMessageType = .success
                automationMessage = "Demo: profile reinstall request simulated."
            }
            return
        }
        
        MDMAgent.reinstallProfile { success, message in
            isRequestingProfile = false
            if success {
                automationMessage = localizedString("message_reinstall_success", language: language)
                automationMessageType = .success
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    checkProfileStatus()
                }
            } else {
                automationMessage = String(format: localizedString("message_reinstall_failed", language: language), message)
                automationMessageType = .error
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                showAutomationMessage = false
            }
        }
    }
}

// MARK: - Enroll Device View
struct EnrollDeviceView: View {
    let language: String
    @Binding var deviceEnrolled: Bool
    let nextAction: () -> Void
    
    @State private var isChecking = false
    @State private var statusMessage = ""
    @State private var messageType: MessageType = .info
    @State private var showMessage = false
    @State private var isTriggering = false
    @State private var hasTriggeredOnce = false
    @State private var isResettingSSO = false
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 16) {
                    Text(localizedString("enroll_device_title", language: language))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text(localizedString("enroll_device_description", language: language))
                        .font(.system(size: 14))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    // Status Section
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            if isChecking || isTriggering {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text(isTriggering ? localizedString("triggering_notification", language: language) : localizedString("checking", language: language))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.gray)
                            } else {
                                Image(systemName: deviceEnrolled ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .foregroundColor(deviceEnrolled ? .green : .orange)
                                    .font(.system(size: 20))
                                
                                Text(deviceEnrolled ? localizedString("enrollment_complete", language: language) :
                                      localizedString("enrollment_pending", language: language))
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(deviceEnrolled ? .green : .orange)
                            }
                            Spacer()
                        }
                        .padding()
                        .background(deviceEnrolled ? Color.green.opacity(0.1) : Color.orange.opacity(0.1))
                    }
                    .background(Color.white)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(deviceEnrolled ? Color.green.opacity(0.3) : Color.orange.opacity(0.3), lineWidth: 1)
                    )
                    
                    // Status message
                    if showMessage && !statusMessage.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: messageType.icon)
                                .font(.system(size: 16))
                                .foregroundColor(messageType.color)
                                .padding(.top, 2)
                            Text(LocalizedStringKey(statusMessage))
                                .font(.system(size: 13))
                                .foregroundColor(.black)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(messageType.backgroundColor)
                        .cornerRadius(8)
                    }
                    
                    // Simple action buttons - only show if not enrolled
                    if !deviceEnrolled {
                        VStack(spacing: 12) {
                            // Primary action - trigger notification (shows system auth dialog)
                            Button(action: triggerNotification) {
                                HStack {
                                    if isTriggering {
                                        ProgressView()
                                            .scaleEffect(0.7)
                                            .frame(width: 18, height: 18)
                                    } else {
                                        Image(systemName: "bell.badge.fill")
                                    }
                                    Text(localizedString("trigger_registration", language: language))
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(isTriggering ? Color.gray : Color.brandAccent)
                                .cornerRadius(8)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .disabled(isTriggering)

                            Button(action: resetPlatformSSOState) {
                                HStack {
                                    if isResettingSSO {
                                        ProgressView()
                                            .scaleEffect(0.7)
                                            .frame(width: 18, height: 18)
                                    } else {
                                        Image(systemName: "arrow.clockwise")
                                    }
                                    Text(localizedString("reset_platform_sso_button", language: language))
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(isResettingSSO ? .gray : Color.brandAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.white)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isResettingSSO ? Color.gray.opacity(0.4) : Color.brandAccent, lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            .disabled(isResettingSSO)
                            
                            // Secondary - open settings manually
                            Button(action: openSettings) {
                                HStack {
                                    Image(systemName: "gearshape.fill")
                                    Text(localizedString("open_settings_button", language: language))
                                }
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.gray)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.gray.opacity(0.1))
                                .cornerRadius(6)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .padding(.top, 8)
                    }
                    
                }
            },
            right: {
                StepIllustration(step: .enrollDevice, language: language,
                                 caption: localizedString("enroll_visual_guide", language: language)) {
                    VStack(spacing: 24) {
                        ZStack {
                            Image(systemName: "shield.checkered")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 160, height: 160)
                                .foregroundColor(Color.gray.opacity(0.3))
                            
                            Image(systemName: deviceEnrolled ? "checkmark.seal.fill" : "key.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 90, height: 90)
                                .foregroundColor(deviceEnrolled ? .green : Color.brandAccent)
                        }
                        
                        Text(localizedString("enroll_visual_guide", language: language))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                PrimaryCTAButton(title: localizedString("continue_now", language: language),
                                 enabled: deviceEnrolled,
                                 action: nextAction)
            }
        )
        .onAppear {
            // Check status immediately
            checkEnrollmentStatus()
            
            // Demo: never fire the real Company Portal registration prompt
            if DemoMode.isEnabled { return }
            
            // Automatically trigger notification if not enrolled and hasn't been triggered yet
            if !deviceEnrolled && !hasTriggeredOnce {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if !deviceEnrolled {
                        triggerNotification()
                    }
                }
            }
            
            // Auto-check every 8 seconds
            Timer.scheduledTimer(withTimeInterval: 8.0, repeats: true) { _ in
                if !deviceEnrolled {
                    checkEnrollmentStatus()
                }
            }
        }
    }
    
    private func checkEnrollmentStatus() {
        isChecking = true
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            deviceEnrolled = MigrationHandler.isDeviceEnrolled()
            isChecking = false
        }
    }
    
    private func triggerNotification() {
        guard !isTriggering else { return }
        
        isTriggering = true
        hasTriggeredOnce = true
        showMessage = true
        messageType = .info
        statusMessage = localizedString("triggering_notification", language: language)
        
        if DemoMode.isEnabled {
            DemoMode.simulate {
                isTriggering = false
                messageType = .success
                statusMessage = "Demo: registration prompt simulated."
            }
            return
        }
        
        PlatformSSO.requestRegistration {
            isTriggering = false
            statusMessage = localizedString("check_notification_instructions", language: language)
            messageType = .info
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                checkEnrollmentStatus()
            }
        }
    }
    
    private func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Users-Groups-Settings.extension") {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
        }
    }

    private func resetPlatformSSOState() {
        guard !isResettingSSO else { return }
        isResettingSSO = true
        showMessage = true
        messageType = .info
        statusMessage = localizedString("resetting_platform_sso", language: language)

        if DemoMode.isEnabled {
            DemoMode.simulate {
                isResettingSSO = false
                messageType = .success
                statusMessage = "Demo: Platform SSO reset simulated."
            }
            return
        }

        PlatformSSO.reset { error in
            isResettingSSO = false
            if let error {
                statusMessage = String(format: localizedString("platform_sso_reset_failed", language: language), error)
                messageType = .error
            } else {
                statusMessage = localizedString("platform_sso_reset_success", language: language)
                messageType = .success
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    checkEnrollmentStatus()
                }
            }
        }
    }
}

// MARK: - Demobilize View
struct DemobilizeView: View {
    let language: String
    @Binding var isMobileAccount: Bool
    let nextAction: () -> Void
    
    @State private var isDemobilizing = false
    @State private var demobilizeMessage = ""
    @State private var demobilizeError = false
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 20) {
                    Text(localizedString("demobilize_account", language: language))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text(localizedString("demobilize_auto_description", language: language))
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    Text(localizedString("demobilize_auto_info", language: language))
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    InfoRow(icon: "lock.shield", text: localizedString("demobilize_what_is_removed", language: language))
                    
                    if !isMobileAccount {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                                .font(.system(size: 24))
                            
                            Text(localizedString("demobilize_success", language: language))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.black)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
                    } else if !demobilizeMessage.isEmpty {
                        HStack(spacing: 12) {
                            Image(systemName: demobilizeError ? "xmark.circle.fill" : "info.circle.fill")
                                .foregroundColor(demobilizeError ? .red : .blue)
                                .font(.system(size: 24))
                            
                            Text(demobilizeMessage)
                                .font(.system(size: 14))
                                .foregroundColor(.black)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(demobilizeError ? Color.red.opacity(0.1) : Color.blue.opacity(0.1))
                        .cornerRadius(8)
                    }
                    
                }
            },
            right: {
                StepIllustration(step: .demobilize, language: language,
                                 caption: localizedString("demobilize_visual_guide", language: language)) {
                    VStack(spacing: 16) {
                        Image(systemName: isMobileAccount ? "person.crop.circle.badge.minus" : "person.crop.circle.badge.checkmark")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .foregroundColor(isMobileAccount ? .gray : Color.brandAccent)
                        
                        Text(localizedString("demobilize_visual_guide", language: language))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                if isMobileAccount {
                    PrimaryCTAButton(title: localizedString("demobilize_automated", language: language),
                                     icon: "person.crop.circle.badge.minus",
                                     enabled: !isDemobilizing,
                                     busy: isDemobilizing,
                                     action: runAutomatedDemobilize)
                } else {
                    PrimaryCTAButton(title: localizedString("next", language: language),
                                     action: nextAction)
                }
            }
        )
        .onAppear(perform: checkAccountStatus)
    }
    
    private func checkAccountStatus() {
        isDemobilizing = true
        demobilizeMessage = localizedString("checking", language: language)
        demobilizeError = false
        DispatchQueue.global(qos: .userInitiated).async {
            // Always re-read the directory here: stale AD authority values are
            // exactly what this step must catch, so never trust the cache.
            SystemStatus.clearCache()
            let mobile = MigrationHandler.isMobileAccount()
            DispatchQueue.main.async {
                isMobileAccount = mobile
                if mobile {
                    demobilizeMessage = ""
                    isDemobilizing = false
                } else {
                    // Account is already local — auto-advance after a brief moment
                    demobilizeMessage = localizedString("account_demobilized_success", language: language)
                    isDemobilizing = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        nextAction()
                    }
                }
            }
        }
    }
    
    private func runAutomatedDemobilize() {
        isDemobilizing = true
        demobilizeMessage = localizedString("demobilizing", language: language)
        demobilizeError = false
        
        if DemoMode.isEnabled {
            DemoMode.simulate {
                isDemobilizing = false
                isMobileAccount = false
                demobilizeMessage = "Demo: account demobilization simulated."
            }
            return
        }
        
        MigrationHandler.demobilizeAccount { success, message in
            isDemobilizing = false
            
            if success {
                // Verify with a fresh directory read before moving on.
                SystemStatus.clearCache()
                let stillMobile = MigrationHandler.isMobileAccount()
                if stillMobile {
                    demobilizeError = true
                    demobilizeMessage = localizedString("demobilization_failed", language: language)
                    isMobileAccount = true
                    return
                }
                demobilizeError = false
                demobilizeMessage = localizedString("account_demobilized_success", language: language)
                isMobileAccount = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    nextAction()
                }
            } else {
                demobilizeError = true
                demobilizeMessage = message
            }
        }
    }
}

// MARK: - Disconnect View
struct DisconnectView: View {
    let language: String
    @Binding var domainDisconnected: Bool
    let nextAction: () -> Void
    
    @State private var isDisconnecting = false
    @State private var isCheckingStatus = false
    @State private var disconnectMessage = ""
    @State private var disconnectError = false
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 20) {
                    Text(localizedString("disconnect_domain", language: language))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text(localizedString("disconnect_auto_info", language: language))
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    Text(localizedString("disconnect_auto_description", language: language))
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    InfoRow(icon: "sparkles", text: localizedString("disconnect_cleanup_info", language: language))
                    
                    if domainDisconnected {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                                .font(.system(size: 24))
                            
                            Text(localizedString("domain_disconnected", language: language))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.black)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
                    } else if isCheckingStatus {
                        HStack(spacing: 12) {
                            ProgressView()
                                .scaleEffect(0.8)
                                .frame(width: 24, height: 24)
                            
                            Text(localizedString("checking", language: language))
                                .font(.system(size: 14))
                                .foregroundColor(.black)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(8)
                    } else if !disconnectMessage.isEmpty {
                        HStack(spacing: 12) {
                            Image(systemName: disconnectError ? "xmark.circle.fill" : "info.circle.fill")
                                .foregroundColor(disconnectError ? .red : .blue)
                                .font(.system(size: 24))
                            
                            Text(disconnectMessage)
                                .font(.system(size: 14))
                                .foregroundColor(.black)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(disconnectError ? Color.red.opacity(0.1) : Color.blue.opacity(0.1))
                        .cornerRadius(8)
                    }
                    
                }
            },
            right: {
                StepIllustration(step: .disconnect, language: language,
                                 caption: localizedString("disconnect_visual_guide", language: language)) {
                    VStack(spacing: 16) {
                        Image(systemName: domainDisconnected ? "network.slash" : "network")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .foregroundColor(domainDisconnected ? Color.brandAccent : .gray)
                        
                        Text(localizedString("disconnect_visual_guide", language: language))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                if !domainDisconnected {
                    PrimaryCTAButton(title: localizedString("run_automated_disconnect", language: language),
                                     icon: "network.slash",
                                     enabled: !(isDisconnecting || isCheckingStatus),
                                     busy: isDisconnecting,
                                     action: runAutomatedDisconnect)
                } else {
                    PrimaryCTAButton(title: localizedString("finish", language: language),
                                     action: nextAction)
                }
            }
        )
        .onAppear(perform: checkDomainStatus)
    }
    
    private func checkDomainStatus() {
        // The initial status probe is separate from the disconnect action:
        // it shows its own "Checking..." row and must always clear it,
        // whether the Mac turns out to be bound or not. Previously the
        // "Checking..." text was left in place whenever the domain was
        // still bound, so users saw it until they clicked the button.
        isCheckingStatus = true
        disconnectMessage = ""
        disconnectError = false
        DispatchQueue.global(qos: .userInitiated).async {
            // Re-read the directory state; the previous step may have
            // changed it and the helper caches results for a few seconds.
            SystemStatus.clearCache()
            let disconnected = MigrationHandler.isDomainDisconnected()
            DispatchQueue.main.async {
                domainDisconnected = disconnected
                disconnectMessage = ""
                isCheckingStatus = false
            }
        }
    }
    
    private func runAutomatedDisconnect() {
        isDisconnecting = true
        disconnectMessage = localizedString("disconnecting", language: language)
        disconnectError = false
        
        if DemoMode.isEnabled {
            DemoMode.simulate {
                isDisconnecting = false
                domainDisconnected = true
                disconnectMessage = "Demo: domain disconnection simulated."
            }
            return
        }
        
        MigrationHandler.disconnectFromDomain { success, message in
            isDisconnecting = false
            disconnectMessage = message
            disconnectError = !success
            
            if success {
                domainDisconnected = true
            }
        }
    }
}

// MARK: - Complete View
struct CompleteView: View {
    private enum CleanupState {
        case idle
        case inProgress
        case success
        case failed
    }
    
    let language: String
    @State private var cleanupState: CleanupState = .idle
    @State private var cleanupMessage: String = ""
    
    var body: some View {
        TwoColumnLayout(
            left: {
                VStack(alignment: .leading, spacing: 20) {
                    Text(localizedString("migration_complete", language: language))
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(Color.brandAccent)
                    
                    Text(localizedString("migration_complete_description", language: language))
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()
                    
                    Text(localizedString("whats_next", language: language))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.black)
                    
                    VStack(alignment: .leading, spacing: 12) {
                        InfoRow(icon: "restart", text: localizedString("next_step1", language: language))
                        InfoRow(icon: "person.badge.key", text: localizedString("next_step2", language: language))
                        InfoRow(icon: "checkmark.shield", text: localizedString("next_step3", language: language))
                    }
                    
                    if AppConfig.current.removeAppWhenComplete {
                        Divider()
                        cleanupStatusCard
                    }
                }
            },
            right: {
                StepIllustration(step: .complete, language: language,
                                 caption: localizedString("success_message", language: language)) {
                    VStack(spacing: 16) {
                        Image(systemName: "checkmark.seal.fill")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .foregroundColor(Color.brandAccent)
                        
                        Text(localizedString("success_message", language: language))
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Color.brandAccent)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            footer: {
                if !AppConfig.current.removeAppWhenComplete {
                    PrimaryCTAButton(title: localizedString("close_app", language: language),
                                     icon: "checkmark",
                                     enabled: cleanupState == .success,
                                     action: AppLock.quit)
                }
            }
        )
        .onAppear {
            triggerCleanupIfNeeded()
        }
    }
    
    @ViewBuilder
    private var cleanupStatusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizedString("deleting_app", language: language))
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.black)
            Group {
                switch cleanupState {
                case .idle, .inProgress:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(cleanupMessage.isEmpty ? localizedString("deleting_app", language: language) : cleanupMessage)
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                    }
                case .success:
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(cleanupMessage.isEmpty ? localizedString("app_deleted_success", language: language) : cleanupMessage)
                            .font(.system(size: 14))
                            .foregroundColor(.green)
                    }
                case .failed:
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: "xmark.octagon.fill")
                                .foregroundColor(.red)
                            Text(cleanupMessage)
                                .font(.system(size: 14))
                                .foregroundColor(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button(action: {
                            triggerCleanupIfNeeded(force: true)
                        }) {
                            HStack {
                                Image(systemName: "arrow.clockwise")
                                Text(localizedString("delete_app_now", language: language))
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.red)
                            .cornerRadius(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .padding()
        .background(Color.brandBackground)
        .cornerRadius(12)
    }
    
    private func triggerCleanupIfNeeded(force: Bool = false) {
        if cleanupState == .inProgress && !force { return }
        cleanupState = .inProgress
        cleanupMessage = localizedString("deleting_app", language: language)
        if DemoMode.isEnabled {
            DemoMode.simulate {
                cleanupState = .success
                cleanupMessage = "Demo: app cleanup simulated (nothing deleted)."
            }
            return
        }
        MigrationHandler.finishMigration { success, message in
            cleanupMessage = message
            cleanupState = success ? .success : .failed
            if success && AppConfig.current.removeAppWhenComplete {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    AppLock.quit()
                }
            }
        }
    }
}

// MARK: - Helper Views
struct InfoRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundColor(Color.brandAccent)
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.black)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct TipRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 16)
                .foregroundColor(.blue)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(.gray)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StepRow: View {
    let number: String
    let text: String
    
    var body: some View {
        HStack(spacing: 12) {
            Text(number)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Color.brandAccent)
                .clipShape(Circle())
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.black)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
