//
//  Theme.swift
//  pSSO Migration
//
//  Colours, background and logo. All derived from AppConfig.
//
import AppKit
import SwiftUI

extension Color {
    static let brandAccent = Color(hex: AppConfig.current.accentColor)
    static let brandBackground = Color(hex: "F4F6FA")
    static let disabledFill = Color(hex: "B3B3B3")

    /// `hex` is RRGGBB.
    init(hex: String) {
        let value = UInt32(hex, radix: 16) ?? 0
        self.init(.sRGB,
                  red: Double(value >> 16 & 0xFF) / 255,
                  green: Double(value >> 8 & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}

enum BrandTheme {
    static let accentGradient = LinearGradient(
        colors: [Color.brandAccent, Color.brandAccent.opacity(0.8)],
        startPoint: .leading, endPoint: .trailing)
}

/// Window background: the configured image, otherwise a gradient in the accent colour.
struct AppBackground: View {
    private static let image = AppConfig.current.backgroundImagePath.flatMap(NSImage.init(contentsOfFile:))

    var body: some View {
        ZStack {
            if let image = Self.image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color(hex: "1E293B")
                LinearGradient(colors: [Color.brandAccent.opacity(0.75), Color.brandAccent.opacity(0.15)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            Color.black.opacity(0.15)
        }
        .ignoresSafeArea()
    }
}

/// Header logo: the configured image, otherwise the organization name.
struct BrandLogo: View {
    private static let image = AppConfig.current.logoPath.flatMap(NSImage.init(contentsOfFile:))

    var body: some View {
        if let image = Self.image {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 220, maxHeight: 32)
                .accessibilityLabel(Text(AppConfig.current.organizationName))
        } else {
            Text(AppConfig.current.organizationName)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
        }
    }
}
