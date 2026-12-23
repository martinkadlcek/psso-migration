//
//  StepIllustration.swift
//  pSSO Migration
//
//  Per-step picture(s) shown in the right column of the wizard.
//
//  HOW THE PICTURES ARE FOUND
//  --------------------------
//  Every wizard step has a base asset name (see `StepImage.assetName`):
//        Step-Welcome, Step-Portal, Step-Profile, Step-Enroll,
//        Step-Demobilize, Step-Disconnect, Step-Complete
//
//  A step can show either ONE picture or a SEQUENCE of pictures:
//
//    * Single picture:   image set named exactly `Step-Enroll`
//    * Sequence:         image sets named `Step-Enroll-1`, `Step-Enroll-2`, ...
//                        (numbering starts at 1, no gaps). The wizard shows
//                        them as pages with "< 2 / 5 >" controls.
//
//  Each page of a sequence has its own instruction text, looked up in
//  Localizable.strings under `<step>_frame_<n>`, e.g. `enroll_frame_1`.
//  When that key is missing the generic step caption is shown instead.
//
//  Language-specific pictures are optional: `Step-Enroll-cs-1` (sequence) or
//  `Step-Enroll-cs` (single) win over the generic set when the wizard runs
//  in Czech.
//
//  NATIVE MOCKUPS TAKE PRECEDENCE
//  ------------------------------
//  When `StepMockup.pageCount(for:)` is non-zero (see StepMockups.swift) the
//  step shows vector recreations of the dialogs instead of asset images.
//  Asset images are only consulted for steps without a mockup.
//
//  While neither a mockup nor an image set exists the wizard keeps showing
//  the SF Symbol fallback that each step view passes in `fallback`.
//
//  Screenshots live as 2x PNGs (Retina). Recommended: crop tightly around
//  the dialog the user has to react to, keep the blue numbered callouts.
//
import SwiftUI
import AppKit

enum StepImage {
    /// Asset-catalog base name for the step picture(s).
    static func assetName(for step: MigrationStep) -> String {
        switch step {
        case .welcome:        return "Step-Welcome"
        case .checkPortal:    return "Step-Portal"
        case .waitForProfile: return "Step-Profile"
        case .enrollDevice:   return "Step-Enroll"
        case .demobilize:     return "Step-Demobilize"
        case .disconnect:     return "Step-Disconnect"
        case .complete:       return "Step-Complete"
        }
    }

    /// Localizable.strings key prefix for per-page instructions.
    static func captionPrefix(for step: MigrationStep) -> String {
        switch step {
        case .welcome:        return "welcome"
        case .checkPortal:    return "portal"
        case .waitForProfile: return "profile"
        case .enrollDevice:   return "enroll"
        case .demobilize:     return "demobilize"
        case .disconnect:     return "disconnect"
        case .complete:       return "complete"
        }
    }

    private static let maxFrames = 20

    private static func load(_ name: String) -> NSImage? {
        guard let img = NSImage(named: name), img.isValid,
              img.size.width > 1, img.size.height > 1 else { return nil }
        return img
    }

    /// All pictures for a step in display order. Empty when no image set is
    /// filled yet (placeholder state).
    static func frames(for step: MigrationStep, language: String) -> [NSImage] {
        let base = assetName(for: step)
        for prefix in ["\(base)-\(language)", base] {
            var result: [NSImage] = []
            for index in 1...maxFrames {
                guard let img = load("\(prefix)-\(index)") else { break }
                result.append(img)
            }
            if !result.isEmpty { return result }
            if let single = load(prefix) { return [single] }
        }
        return []
    }

    /// Returns the first available picture for a step, or `nil` when the
    /// image set is still empty.
    static func image(for step: MigrationStep, language: String) -> NSImage? {
        frames(for: step, language: language).first
    }

    /// Instruction text for a given page (1-based). `nil` when not localized.
    static func frameCaption(for step: MigrationStep, index: Int, language: String) -> String? {
        let key = "\(captionPrefix(for: step))_frame_\(index)"
        let value = localizedString(key, language: language)
        return value == key ? nil : value
    }
}

/// Shows the step picture(s) when present in the asset catalog, otherwise
/// the provided fallback (the original SF Symbol placeholder).
struct StepIllustration<Fallback: View>: View {
    let step: MigrationStep
    let language: String
    let caption: String?
    let maxHeight: CGFloat
    @ViewBuilder let fallback: () -> Fallback

    @State private var page = 0

    init(step: MigrationStep,
         language: String,
         caption: String? = nil,
         maxHeight: CGFloat = 250,
         @ViewBuilder fallback: @escaping () -> Fallback) {
        self.step = step
        self.language = language
        self.caption = caption
        self.maxHeight = maxHeight
        self.fallback = fallback
    }

    /// One page of the illustration: a native mockup or an asset image.
    private enum Page {
        case mockup(Int)      // 1-based page in StepMockups.swift
        case image(NSImage)
    }

    private var pages: [Page] {
        let mockups = StepMockup.pageCount(for: step)
        if mockups > 0 { return (1...mockups).map { .mockup($0) } }
        return StepImage.frames(for: step, language: language).map { .image($0) }
    }

    var body: some View {
        let frames = pages
        if frames.isEmpty {
            fallback()
        } else {
            let index = min(max(page, 0), frames.count - 1)
            VStack(spacing: 16) {
                pageView(frames[index])
                    .frame(maxWidth: .infinity, maxHeight: maxHeight)
                    .accessibilityLabel(Text(step.title(language: language)))
                    .id(index)
                    .transition(.opacity)

                if let text = captionText(index: index), !text.isEmpty {
                    let isInstruction = StepImage.frameCaption(for: step, index: index + 1, language: language) != nil
                    Text(text)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(isInstruction ? .black : .gray)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44, alignment: .top)
                        .animation(nil, value: index)
                }

                if frames.count > 1 {
                    pager(count: frames.count, index: index)
                }
            }
            .onChange(of: language) { page = 0 }
        }
    }

    @ViewBuilder
    private func pageView(_ pageContent: Page) -> some View {
        switch pageContent {
        case .mockup(let number):
            // Scale the fixed-size mockup down so picture + caption + pager
            // fit the column without scrolling.
            let size = StepMockup.designSize(for: step, page: number)
            let scale = min(1, maxHeight / size.height, 440 / size.width)
            StepMockup.view(for: step, page: number)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale, anchor: .center)
                .frame(width: size.width * scale, height: size.height * scale)
        case .image(let image):
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 6)
        }
    }

    private func captionText(index: Int) -> String? {
        StepImage.frameCaption(for: step, index: index + 1, language: language) ?? caption
    }

    private func pager(count: Int, index: Int) -> some View {
        HStack(spacing: 14) {
            pagerButton(systemName: "chevron.left",
                        label: localizedString("frame_previous", language: language),
                        enabled: index > 0) {
                withAnimation(.easeInOut(duration: 0.2)) { page = index - 1 }
            }

            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Circle()
                        .fill(i == index ? Color.brandAccent : Color.black.opacity(0.15))
                        .frame(width: 7, height: 7)
                        .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { page = i } }
                }
            }

            Text("\(index + 1) / \(count)")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
                .monospacedDigit()

            pagerButton(systemName: "chevron.right",
                        label: localizedString("frame_next", language: language),
                        enabled: index < count - 1) {
                withAnimation(.easeInOut(duration: 0.2)) { page = index + 1 }
            }
        }
        .padding(.top, 2)
    }

    private func pagerButton(systemName: String, label: String, enabled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(enabled ? Color.brandAccent : Color.gray.opacity(0.4))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.black.opacity(0.05)))
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
    }
}
