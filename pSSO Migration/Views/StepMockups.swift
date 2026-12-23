//
//  StepMockups.swift
//  pSSO Migration
//
//  Native, vector recreations of the system / Microsoft dialogs the user has
//  to react to during the migration, drawn with the configured organization
//  name and accent colour. Each is drawn at a fixed design size that fits the
//  right column (<= 400 x 340 pt).
//
//  Dialog text is intentionally left in English: the captions under the
//  pictures (`<step>_frame_<n>` strings) refer to the buttons by their
//  English names in both languages.
//
//  Adding a page: extend `StepMockup.pageCount(for:)` and `StepMockup.view`.
//
import SwiftUI
import AppKit

// MARK: - Registry

enum StepMockup {
    /// Number of mockup pages available for a step. Zero means "no mockup",
    /// the illustration view then falls back to asset images / SF Symbols.
    static func pageCount(for step: MigrationStep) -> Int {
        switch step {
        case .enrollDevice: return 7
        case .demobilize:   return 2
        case .disconnect:   return 1
        case .complete:     return AppConfig.current.removeAppWhenComplete ? 1 : 0
        case .welcome, .checkPortal, .waitForProfile: return 0
        }
    }

    /// Natural size of a mockup page in points, including the 40 pt leading
    /// gutter for the callout badges. Used to scale pages down to fit the
    /// right column.
    static func designSize(for step: MigrationStep, page: Int) -> CGSize {
        switch (step, page) {
        case (.enrollDevice, 1): return CGSize(width: 420, height: 170)
        case (.enrollDevice, 2): return CGSize(width: 370, height: 330)
        case (.enrollDevice, 3): return CGSize(width: 330, height: 310)
        case (.enrollDevice, 4): return CGSize(width: 420, height: 294)
        case (.enrollDevice, 5): return CGSize(width: 420, height: 272)
        case (.enrollDevice, 6): return CGSize(width: 360, height: 260)
        case (.enrollDevice, 7): return CGSize(width: 340, height: 285)
        case (.demobilize, 1):   return CGSize(width: 360, height: 258)
        case (.demobilize, 2):   return CGSize(width: 370, height: 210)
        case (.disconnect, 1),
             (.complete, 1):     return CGSize(width: 330, height: 266)
        default:                 return CGSize(width: 360, height: 300)
        }
    }

    /// Mockup for a given 1-based page.
    @ViewBuilder
    static func view(for step: MigrationStep, page: Int) -> some View {
        switch (step, page) {
        case (.enrollDevice, 1): NotificationCenterMockup()
        case (.enrollDevice, 2): SSOForMacIntroMockup()
        case (.enrollDevice, 3): SyncPasswordsMockup()
        case (.enrollDevice, 4): EntraSignInMockup()
        case (.enrollDevice, 5): EntraPasswordMockup()
        case (.enrollDevice, 6): OrganizationSignInMockup()
        case (.enrollDevice, 7): RegistrationCompleteMockup()
        case (.demobilize, 1):   AdminAuthMockup()
        case (.demobilize, 2):   AllowAdministerMockup()
        case (.disconnect, 1),
             (.complete, 1):     WantsToMakeChangesMockup()
        default:                 EmptyView()
        }
    }
}

// MARK: - Palette & building blocks

private let organization = AppConfig.current.organizationName

private enum Mock {
    static let callout       = Color.brandAccent  // callouts use the accent colour
    static let calloutFill   = Color.brandAccent.opacity(0.10)
    static let systemBlue    = Color(hex: "0A7AFF")
    static let panel         = Color(hex: "F2F2F4")   // macOS alert background
    static let panelBorder   = Color.black.opacity(0.10)
    static let field         = Color.white
    static let fieldBorder   = Color.black.opacity(0.14)
    static let secondaryBtn  = Color(hex: "E3E3E6")
    static let textPrimary   = Color(hex: "1D1D1F")
    static let textSecondary = Color(hex: "6E6E73")
    static let placeholder   = Color(hex: "A1A1A6")
    static let msBlue        = Color(hex: "0067B8")
    static let dialogRadius: CGFloat = 14
}

/// Numbered badge with a small tail pointing right (towards the target).
private struct CalloutBadge: View {
    let number: Int
    var size: CGFloat = 34

    var body: some View {
        ZStack(alignment: .trailing) {
            Circle()
                .fill(Mock.callout)
                .frame(width: size, height: size)
            Triangle()
                .fill(Mock.callout)
                .frame(width: size * 0.34, height: size * 0.5)
                .offset(x: size * 0.22)
            Text("\(number)")
                .font(.system(size: size * 0.6, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: size, height: size)
        }
        .shadow(color: Color.black.opacity(0.18), radius: 3, x: 0, y: 2)
        .accessibilityHidden(true)
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
            return p
        }
    }
}

private extension View {
    /// Highlights the view with the manual-style ring + tint and hangs a
    /// numbered badge off its left edge. The badge intentionally overflows
    /// the dialog bounds, so mockups reserve a little horizontal padding.
    func callout(_ number: Int, cornerRadius: CGFloat = 8, badgeOffset: CGFloat = -6) -> some View {
        self
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Mock.calloutFill)
                    .allowsHitTesting(false)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Mock.callout, lineWidth: 3)
                    .padding(-3)
            )
            .overlay(alignment: .leading) {
                CalloutBadge(number: number)
                    .offset(x: -34 + badgeOffset)
            }
    }
}

/// The rounded, softly shadowed panel every macOS alert / sheet sits in.
private struct DialogPanel<Content: View>: View {
    var width: CGFloat
    var background: Color = Mock.panel
    var radius: CGFloat = Mock.dialogRadius
    @ViewBuilder var content: () -> Content

    var body: some View {
        // No clipShape here on purpose: callout badges hang outside the
        // panel and must not be cut off. Content is padded, so nothing
        // else reaches the rounded corners.
        content()
            .frame(width: width)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(background)
                    .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Mock.panelBorder, lineWidth: 1)
            )
    }
}

/// Capsule button in the style of macOS alerts (Big Sur and later).
private struct MacButton: View {
    let title: String
    var prominent = false
    var width: CGFloat? = nil
    var height: CGFloat = 30

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: prominent ? .semibold : .regular))
            .foregroundColor(prominent ? .white : Mock.textPrimary)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .frame(width: width, height: height)
            .background(Capsule().fill(prominent ? Mock.systemBlue : Mock.secondaryBtn))
    }
}

/// Square-cornered button used by the Microsoft sign-in web page.
private struct WebButton: View {
    let title: String
    var prominent = true

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(prominent ? .white : Mock.textPrimary)
            .frame(width: 96, height: 30)
            .background(prominent ? Mock.msBlue : Mock.secondaryBtn)
    }
}

/// Rounded text field. `value` renders as entered text, otherwise the
/// placeholder shows in gray. `secure` renders bullets.
private struct MacTextField: View {
    var placeholder: String = ""
    var value: String? = nil
    var secure = false
    var height: CGFloat = 30
    var alignment: Alignment = .leading
    var selected = false

    var body: some View {
        HStack {
            if let value = value {
                Text(secure ? String(repeating: "•", count: 16) : value)
                    .font(.system(size: 13, weight: secure ? .bold : .semibold))
                    .foregroundColor(selected ? .white : Mock.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, selected ? 6 : 0)
                    .padding(.vertical, selected ? 2 : 0)
                    .background(selected ? Mock.callout : Color.clear)
                    .cornerRadius(3)
            } else {
                Text(placeholder)
                    .font(.system(size: 13))
                    .foregroundColor(Mock.placeholder)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: alignment)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Mock.field))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Mock.fieldBorder, lineWidth: 1))
    }
}

/// Company Portal style app icon: blue tiles with a person silhouette.
private struct CompanyPortalIcon: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.12), radius: 3, x: 0, y: 1)
            ZStack(alignment: .bottomLeading) {
                VStack(spacing: size * 0.04) {
                    HStack(spacing: size * 0.04) {
                        tile(Color(hex: "2F7DE1")); tile(Color(hex: "5FA9F5"))
                    }
                    HStack(spacing: size * 0.04) {
                        tile(Color(hex: "1B5FB4")); tile(Color(hex: "3D8EEA"))
                    }
                }
                .frame(width: size * 0.56, height: size * 0.5)
                .offset(x: size * 0.1, y: -size * 0.05)
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundColor(Color(hex: "5DB3F0"))
                    .offset(x: -size * 0.02, y: size * 0.06)
            }
        }
        .frame(width: size, height: size)
    }

    private func tile(_ c: Color) -> some View {
        Rectangle().fill(c)
    }
}

/// Icon of this app.
private struct ThisAppIcon: View {
    var size: CGFloat = 44
    var body: some View {
        Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable()
            .frame(width: size, height: size)
    }
}

/// Yellow padlock used by macOS authorization prompts, with an optional badge.
private struct AuthLockIcon<Badge: View>: View {
    var size: CGFloat = 52
    @ViewBuilder var badge: () -> Badge

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: "lock.fill")
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(
                    LinearGradient(colors: [Color(hex: "FFD25A"), Color(hex: "F0A020")],
                                   startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: Color.black.opacity(0.15), radius: 2, x: 0, y: 1)
            badge()
                .offset(x: size * 0.18, y: size * 0.12)
        }
        .frame(width: size * 1.1, height: size * 1.05)
    }
}

/// Four-square Microsoft logo with the wordmark.
private struct MicrosoftLogo: View {
    var body: some View {
        HStack(spacing: 6) {
            VStack(spacing: 2) {
                HStack(spacing: 2) { sq("F25022"); sq("7FBA00") }
                HStack(spacing: 2) { sq("00A4EF"); sq("FFB900") }
            }
            Text("Microsoft")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color(hex: "5E5E5E"))
        }
    }
    private func sq(_ hex: String) -> some View {
        Rectangle().fill(Color(hex: hex)).frame(width: 8, height: 8)
    }
}

/// Window chrome for the "Register your device with Microsoft Entra" web view.
private struct EntraWindow<Content: View>: View {
    var width: CGFloat = 380
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Text("Register your device with Microsoft Entra")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Mock.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 26)
            Divider().opacity(0.4)
            content()
            Divider().opacity(0.4)
            HStack {
                Image(systemName: "info.circle")
                    .font(.system(size: 12))
                Text("More information")
                    .font(.system(size: 11))
                Spacer()
                Text("Close")
                    .font(.system(size: 11))
                    .padding(.horizontal, 10)
                    .frame(height: 20)
                    .overlay(Capsule().stroke(Color.black.opacity(0.35), lineWidth: 1))
            }
            .foregroundColor(Mock.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 34)
        }
        .frame(width: width)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Mock.panelBorder, lineWidth: 1))
    }
}

// MARK: - Enroll 1: Notification Center

private struct NotificationCenterMockup: View {
    private var clock: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEE d. M.  HH:mm"
        return f.string(from: Date())
    }

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: "3B4A6B"), Color(hex: "8A93A8")],
                           startPoint: .top, endPoint: .bottom)

            VStack(alignment: .trailing, spacing: 14) {
                // Menu bar
                HStack(spacing: 14) {
                    Spacer()
                    ForEach(["shield.lefthalf.filled", "wifi", "battery.100", "magnifyingglass"], id: \.self) {
                        Image(systemName: $0).font(.system(size: 11, weight: .semibold))
                    }
                    Text(clock)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(Color.white.opacity(0.18))
                        .cornerRadius(5)
                        .callout(1, cornerRadius: 5)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Color.black.opacity(0.22))

                // Notification
                HStack(alignment: .top, spacing: 12) {
                    CompanyPortalIcon(size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Registration Required")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Use your identity provider password to log in to your Mac.")
                            .font(.system(size: 12))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundColor(Mock.textPrimary)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(width: 300)
                .background(Color.white.opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: Color.black.opacity(0.18), radius: 8, x: 0, y: 4)
                .callout(2, cornerRadius: 12)
                .padding(.trailing, 12)
            }
        }
        .frame(width: 380, height: 170)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Mock.panelBorder, lineWidth: 1))
        .padding(.leading, 40)
    }
}

// MARK: - Enroll 2: "Single Sign-On for Mac" intro sheet

private struct SSOForMacIntroMockup: View {
    var body: some View {
        DialogPanel(width: 330, background: .white) {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Spacer(); CompanyPortalIcon(size: 40); Spacer() }
                    .padding(.top, 18)

                Text("Single Sign-On for Mac")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Mock.textPrimary)

                VStack(alignment: .leading, spacing: 10) {
                    feature("lock.laptopcomputer", "Automatically Registered",
                            "Your Mac is registered to use single sign-on with \(organization)")
                    feature("key", "Passwords Sync",
                            "Your Mac password automatically syncs with your \(organization) password.")
                    feature("building.2", "Access to Apps and Data",
                            "Use your \(organization) password to access your organization's apps, personal data, and this Mac.")
                }

                HStack(spacing: 10) {
                    Spacer()
                    MacButton(title: "Not Now", width: 90)
                    MacButton(title: "Continue", prominent: true, width: 110)
                        .callout(1, cornerRadius: 15)
                }
                .padding(.top, 6)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 22)
        }
        .padding(.leading, 40)
    }

    private func feature(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .light))
                .foregroundColor(Mock.systemBlue)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(Mock.textPrimary)
                Text(text).font(.system(size: 10.5)).foregroundColor(Mock.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Enroll 3: Sync passwords / Unlock

private struct SyncPasswordsMockup: View {
    var body: some View {
        DialogPanel(width: 290) {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Spacer(); AuthLockIcon(size: 44) { EmptyView() }; Spacer() }
                    .padding(.top, 16)

                Text("Sync Mac and \u{201C}\(organization)\u{201D} passwords?")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Mock.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("This will allow you to access your organizational data, personal data, and Mac using only your \u{201C}\(organization)\u{201D} password.")
                    .font(.system(size: 11))
                    .foregroundColor(Mock.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Enter your password to allow this.")
                    .font(.system(size: 11))
                    .foregroundColor(Mock.textPrimary)

                MacTextField(value: CurrentUser.fullName, height: 26)
                    .opacity(0.55)
                MacTextField(placeholder: "Password", height: 26)
                    .callout(1, cornerRadius: 7)

                HStack(spacing: 10) {
                    MacButton(title: "Cancel", height: 28)
                    MacButton(title: "Unlock", prominent: true, height: 28)
                        .callout(2, cornerRadius: 14)
                }
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 18)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Enroll 4: Microsoft sign-in (email)

private struct EntraSignInMockup: View {
    var body: some View {
        EntraWindow {
            ZStack {
                LinearGradient(colors: [Color(hex: "EEF1F8"), Color(hex: "EEF4F8")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(alignment: .leading, spacing: 10) {
                    MicrosoftLogo()
                    Text("Sign in")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Mock.textPrimary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(CurrentUser.email)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Mock.callout)
                            .cornerRadius(3)
                            .padding(.bottom, 4)
                        Rectangle().fill(Mock.msBlue).frame(height: 1)
                    }
                    .frame(width: 210, alignment: .leading)
                    .callout(1, cornerRadius: 6)
                    Text("Can\u{2019}t access your account?")
                        .font(.system(size: 11))
                        .foregroundColor(Mock.msBlue)
                    HStack {
                        Spacer()
                        WebButton(title: "Next").callout(2, cornerRadius: 3)
                    }
                    .padding(.top, 6)
                }
                .padding(20)
                .frame(width: 270)
                .background(Color.white)
                .shadow(color: Color.black.opacity(0.12), radius: 6, x: 0, y: 2)
                .padding(.vertical, 18)
            }
        }
        .padding(.leading, 40)
    }
}

// MARK: - Enroll 5: Microsoft sign-in (password)

private struct EntraPasswordMockup: View {
    var body: some View {
        EntraWindow {
            HStack(spacing: 0) {
                LinearGradient(colors: [Color(hex: "D7E2F6"), Color(hex: "BFCCE7")],
                               startPoint: .top, endPoint: .bottom)
                    .frame(width: 90)
                    .overlay(
                        Image(systemName: "person.crop.rectangle")
                            .font(.system(size: 30, weight: .thin))
                            .foregroundColor(Color.white.opacity(0.7))
                    )

                VStack(alignment: .leading, spacing: 10) {
                    Text(organization.uppercased())
                        .font(.system(size: 13, weight: .heavy))
                        .tracking(2)
                        .foregroundColor(Mock.textPrimary)
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.left").font(.system(size: 11))
                            .foregroundColor(Mock.textSecondary)
                        Text(CurrentUser.email)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Mock.callout).cornerRadius(3)
                    }
                    Text("Enter password")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Mock.textPrimary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(repeating: "•", count: 18) + "|")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Mock.textPrimary)
                        Rectangle().fill(Mock.msBlue).frame(height: 1)
                    }
                    .frame(width: 200, alignment: .leading)
                    .callout(1, cornerRadius: 6)
                    HStack {
                        Spacer()
                        WebButton(title: "Sign in").callout(2, cornerRadius: 3)
                    }
                    .padding(.top, 4)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white)
            }
            .frame(height: 210)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Enroll 6: organization sign-in prompt (Company Portal)

private struct OrganizationSignInMockup: View {
    var body: some View {
        DialogPanel(width: 320) {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Spacer(); CompanyPortalIcon(size: 44); Spacer() }
                    .padding(.top, 18)

                Text("\(organization)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Mock.textPrimary)
                Text("Sign in with your \(organization) username and password.")
                    .font(.system(size: 11))
                    .foregroundColor(Mock.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                MacTextField(value: CurrentUser.email, height: 28, selected: true)
                MacTextField(placeholder: "Password", height: 28)
                    .callout(1, cornerRadius: 7)

                HStack(spacing: 10) {
                    MacButton(title: "Cancel", height: 28)
                    MacButton(title: "Sign In", prominent: true, height: 28)
                        .callout(2, cornerRadius: 14)
                }
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 20)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Enroll 7: Registration complete

private struct RegistrationCompleteMockup: View {
    var body: some View {
        DialogPanel(width: 300, background: .white) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 60, weight: .regular))
                        .foregroundColor(Mock.systemBlue)
                    Spacer()
                }
                .padding(.top, 28)
                .padding(.bottom, 20)

                Text("Single Sign-On for Mac")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Mock.textPrimary)
                Text("Registration Complete")
                    .font(.system(size: 13))
                    .foregroundColor(Mock.textSecondary)

                Spacer().frame(height: 90)

                HStack {
                    Spacer()
                    MacButton(title: "Close", prominent: true, width: 100)
                        .callout(1, cornerRadius: 15)
                }
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 22)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Demobilize 1: Administrator Authentication Required (this app)

private struct AdminAuthMockup: View {
    var body: some View {
        DialogPanel(width: 320) {
            VStack(alignment: .leading, spacing: 10) {
                ThisAppIcon(size: 44)
                    .padding(.top, 18)

                Text("Administrator Authentication Required")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Mock.textPrimary)
                Text("Please enter your current account password (the one you use to log into this Mac).")
                    .font(.system(size: 11))
                    .foregroundColor(Mock.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                MacTextField(placeholder: "Password", height: 28)
                    .callout(1, cornerRadius: 7)

                VStack(spacing: 8) {
                    MacButton(title: "Continue Now", prominent: true, height: 28)
                        .callout(2, cornerRadius: 14)
                    MacButton(title: "Cancel", height: 28)
                }
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 20)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Demobilize 2: "would like to administer your computer"

private struct AllowAdministerMockup: View {
    var body: some View {
        DialogPanel(width: 330) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(LinearGradient(colors: [Color(hex: "9A9AA0"), Color(hex: "5E5E64")],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: 48, height: 48)
                            .overlay(
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(Color.white.opacity(0.9))
                            )
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Mock.systemBlue)
                            .frame(width: 22, height: 22)
                            .overlay(Image(systemName: "hand.raised.fill")
                                        .font(.system(size: 12)).foregroundColor(.white))
                            .offset(x: 6, y: 6)
                    }
                    Spacer()
                    Text("?")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Mock.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Mock.secondaryBtn))
                }
                .padding(.top, 18)

                Text("\u{201C}pSSO Migration\u{201D} would like to administer your computer. Administration can include modifying passwords, networking, and system settings.")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Mock.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    MacButton(title: "Don\u{2019}t Allow", height: 30)
                    MacButton(title: "Allow", prominent: true, height: 30)
                        .callout(1, cornerRadius: 15)
                }
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .padding(.horizontal, 20)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Disconnect / Complete: "pSSO Migration wants to make changes"

private struct WantsToMakeChangesMockup: View {
    var body: some View {
        DialogPanel(width: 290) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Spacer()
                    AuthLockIcon(size: 44) { ThisAppIcon(size: 20) }
                    Spacer()
                }
                .padding(.top, 16)

                Text("pSSO Migration")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Mock.textPrimary)
                Text("pSSO Migration wants to make changes.")
                    .font(.system(size: 11))
                    .foregroundColor(Mock.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Enter your password to allow this.")
                    .font(.system(size: 11))
                    .foregroundColor(Mock.textPrimary)

                MacTextField(value: CurrentUser.fullName, height: 26, selected: true)
                MacTextField(placeholder: "Password", height: 26)
                    .callout(1, cornerRadius: 7)

                HStack(spacing: 10) {
                    MacButton(title: "Cancel", height: 28)
                    MacButton(title: "OK", prominent: true, height: 28)
                        .callout(2, cornerRadius: 14)
                }
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 18)
        }
        .padding(.leading, 40)
    }
}
