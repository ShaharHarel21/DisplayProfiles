import SwiftUI
import AppKit

/// Whether the first-open window appears, and whether closing it is the end.
/// A saved profile ends it. So does leaving while two or more displays are connected.
/// Leaving with fewer than two comes back on the next launch, until a profile exists.
enum Onboarding {
    static let completedKey = "onboardingCompleted"

    static func shouldShow(completed: Bool, profileCount: Int) -> Bool {
        !completed && profileCount == 0
    }

    /// Two or more displays means they could have saved and chose not to.
    static func finishesOnLeave(displayCount: Int) -> Bool { displayCount > 1 }

    static func isCompleted(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: completedKey)
    }

    static func complete(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: completedKey)
    }

    /// The window closed before Save. With two or more displays, that choice sticks.
    static func noteClosed(displayCount: Int, defaults: UserDefaults = .standard) {
        guard !isCompleted(defaults) else { return }
        if finishesOnLeave(displayCount: displayCount) { complete(defaults) }
    }
}

/// The three-screen mark, drawn in the brand blue. Same tiles as the menu-bar icon, centred on the 256 grid.
struct BrandMark: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height) / 256
            context.translateBy(x: size.width / 2 - 128 * s, y: size.height / 2 - 128 * s)
            context.scaleBy(x: s, y: s)
            for path in [Icon.tile(36, 24, 56, 208, [14, 14, 14, 14]),
                         Icon.tile(112, 24, 108, 94, [14, 80, 14, 14]),
                         Icon.tile(112, 138, 108, 94, [14, 14, 80, 14])] {
                context.fill(Path(path), with: .color(Theme.accent))
            }
        }
        .accessibilityHidden(true)
    }
}

/// First open: what the app does, then a name for this desk, then confirmation.
struct OnboardingView: View {
    @EnvironmentObject private var app: AppController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .intro
    @State private var name: String = L.t("Office")
    @State private var savedName = ""
    @State private var savedDisplays: [DisplayConfig] = []
    @FocusState private var nameFocused: Bool

    private enum Step: Int, CaseIterable {
        case intro, desk, saved
        var number: Int { rawValue + 1 }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch step {
                case .intro: intro
                case .desk: desk
                case .saved: saved
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            actions
                .padding(.top, 8)
            stepDots
                .padding(.top, 18)
        }
        .padding(.horizontal, 32)
        .padding(.top, 28)
        .padding(.bottom, 22)
        .frame(width: 440, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Theme.accent)
        .environment(\.layoutDirection, L.direction)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: step)
        .onChange(of: step) { new in
            if new == .desk && app.canSaveLayout { nameFocused = true }
        }
        .onChange(of: app.connected) { _ in
            if step == .desk && app.canSaveLayout { nameFocused = true }
        }
    }

    private var intro: some View {
        VStack(spacing: 16) {
            BrandMark().frame(width: 88, height: 88)
            VStack(spacing: 8) {
                Text(L.t("Display Profiles"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Text(L.t("Each desk remembers its layout."))
                    .font(.title.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(L.t("Next time these screens connect, they go back."))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var desk: some View {
        let live = DisplayManager.captureCurrent()
        return VStack(spacing: 14) {
            Text(L.t("This desk"))
                .font(.title2.weight(.semibold))
            stage(live)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.t("Connected displays: %d", live.count))
            Text(L.t("Connected displays: %d", live.count))
                .font(.callout)
                .foregroundStyle(.secondary)
            if app.canSaveLayout {
                TextField(L.t("Profile name"), text: $name)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .focused($nameFocused)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .accessibilityLabel(L.t("Profile name"))
            } else {
                Text(L.t("Plug in another display. This window stays open."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var saved: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 36))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(L.t("Saved."))
                .font(.title.weight(.semibold))
            Text(savedName)
                .font(.title3)
                .lineLimit(1)
            stage(savedDisplays, height: 120)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.t("%d displays", savedDisplays.count))
            Text(L.t("Next time these displays connect, this layout comes back."))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stage(_ displays: [DisplayConfig], height: CGFloat = 150) -> some View {
        LayoutThumbnail(displays: displays, active: true)
            .padding(16)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(Color(nsColor: .separatorColor)))
            .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 8) {
            switch step {
            case .intro:
                primary(L.t("Continue")) { step = .desk }
                leave
            case .desk:
                if app.canSaveLayout {
                    primary(L.t("Save")) { save() }
                        .disabled(trimmedName.isEmpty)
                } else {
                    Text(L.t("Connect a second display to save"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 28)
                }
                leave
            case .saved:
                primary(L.t("Done")) { Windows.closeOnboarding() }
            }
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.button)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .frame(width: 240)
    }

    private var leave: some View {
        Button(L.t("Not now")) { Windows.closeOnboarding() }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .keyboardShortcut(.cancelAction)
    }

    private var stepDots: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule()
                    .fill(s == step ? Theme.accent : Color.primary.opacity(0.18))
                    .frame(width: s == step ? 16 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Step %d of %d", step.number, Step.allCases.count))
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        let trimmed = trimmedName
        guard app.canSaveLayout, !trimmed.isEmpty else { return }
        savedDisplays = DisplayManager.captureCurrent()
        savedName = trimmed
        app.saveCurrent(name: trimmed)
        Onboarding.complete()
        step = .saved
    }
}
