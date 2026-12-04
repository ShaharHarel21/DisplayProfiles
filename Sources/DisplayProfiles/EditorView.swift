import SwiftUI

struct EditorView: View {
    @EnvironmentObject var app: AppController
    @ObservedObject private var hotKeys = HotKeyCenter.shared
    @State var profile: Profile
    @State private var selected: String?
    @State private var dragBox: [String: Arrangement.Box] = [:]   // where a display sits while it is dragged
    @FocusState private var canvasFocused: Bool
    @State private var guidesOn = false
    @State private var shortcutNote: (text: String, isError: Bool)?   // why the shortcut was refused, or a warning about it

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L.t("Profile name"), text: $profile.name).textFieldStyle(.roundedBorder)
            shortcutRow
            Text(L.t("Drag displays to arrange them. Edges snap together.")).font(.caption).foregroundStyle(.secondary)
            GeometryReader { geo in
                let f = fit(in: geo.size)
                ZStack(alignment: .topLeading) {
                    ForEach(profile.displays) { d in tile(d, f) }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .frame(height: 280)
            .focusable()
            .focused($canvasFocused)
            .onMoveCommand { dir in   // arrow keys: 1 pt, only along a shared edge (Shift: hidden buttons below)
                switch dir {
                case .up: nudgeSelected(0, -1)
                case .down: nudgeSelected(0, 1)
                case .left: nudgeSelected(-1, 0)
                case .right: nudgeSelected(1, 0)
                @unknown default: break
                }
            }
            .background(Color.secondary.opacity(0.08)).cornerRadius(8)
            .environment(\.layoutDirection, .leftToRight) // physical layout is never mirrored
            if let k = selected, let i = profile.displays.firstIndex(where: { $0.key == k }) {
                detail(i)
            } else { Text(L.t("Select a display to edit")).foregroundStyle(.secondary) }
            HStack {
                Button { commitEdits { app.apply(profile, manual: true); if guidesOn { GuidePreview.saved() } } } label: {
                    Label(L.t("Apply changes"), systemImage: "play.fill")
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!app.canApply(profile))   // its displays are not the ones connected now
                .help(L.t("Apply changes") + " \u{2066}(⌘↩)\u{2069}")
                Toggle(isOn: Binding(get: { guidesOn }, set: { on in
                    guidesOn = on
                    if on { GuidePreview.start(profile, selected: selected) } else { GuidePreview.stop() }
                })) { Label(L.t("Guide lines"), systemImage: "ruler") }
                    .toggleStyle(.button)
                    .keyboardShortcut("g")
                    .disabled(!guidesOn && !(GuidePreview.canShow(profile) && GuidePreview.rotationsMatch(profile)))
                    .help(L.t("Shows this layout on your screens with a guide line through the middle display and every display next to it. Changes here move the screens at once: Save keeps them, turning the line off puts the screens back.") + " \u{2066}(⌘G)\u{2069}")
                Spacer()
                Button(L.t("Save")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .help(L.t("Saves the profile and applies it when its displays are connected.") + " \u{2066}(⌘S)\u{2069}")
            }
        }.padding().frame(minWidth: 560, minHeight: 520)
        // zero-size buttons carry the shortcuts with no visible control (not .hidden(): those get no keys)
        .background {
            Group {
                Button("") { save() }.keyboardShortcut("s")
                Button("") { cycleDisplay(1) }.keyboardShortcut("]")
                Button("") { cycleDisplay(-1) }.keyboardShortcut("[")
                // Shift+arrow as shortcuts (onMoveCommand can't see Shift); off unless the canvas has focus, so text fields keep selection
                Button("") { nudgeSelected(0, -1, steps: 10) }.keyboardShortcut(.upArrow, modifiers: .shift).disabled(!canvasFocused)
                Button("") { nudgeSelected(0, 1, steps: 10) }.keyboardShortcut(.downArrow, modifiers: .shift).disabled(!canvasFocused)
                Button("") { nudgeSelected(-1, 0, steps: 10) }.keyboardShortcut(.leftArrow, modifiers: .shift, localization: .withoutMirroring).disabled(!canvasFocused)
                Button("") { nudgeSelected(1, 0, steps: 10) }.keyboardShortcut(.rightArrow, modifiers: .shift, localization: .withoutMirroring).disabled(!canvasFocused)
            }
            .focusable(false)
            .frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
        }
        .environment(\.layoutDirection, L.direction)
        // with the guide lines on, every edit moves the real screens and the lines at once
        .onChange(of: profile) { p in if guidesOn { GuidePreview.update(p, selected: selected) } }
        .onChange(of: selected) { k in if guidesOn { GuidePreview.update(profile, selected: k) } }
        .onDisappear { if guidesOn { GuidePreview.stop(); guidesOn = false } }   // unsaved changes go back
        .onAppear { if let c = profile.shortcut { evaluateShortcut(c) } }
    }

    /// "Shortcut": record a key combo that applies this profile from anywhere. Saved with the profile (⌘S).
    var shortcutRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(L.t("Shortcut"))
                ShortcutField(combo: profile.shortcut, inactive: hotKeys.isInactive(profile.id),
                              onRecord: recordShortcut) { hint in
                    shortcutNote = hint.map { ($0, false) }
                }
                .frame(width: 160)
                .help(hotKeys.isInactive(profile.id)
                      ? L.t("This shortcut couldn't be turned on. Another app may be using it.")
                      : L.t("Click, then press the keys. Esc cancels. It needs ⌘, ⌥ or ⌃."))
                if profile.shortcut != nil {
                    Button { profile.shortcut = nil; shortcutNote = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless).help(L.t("Clear shortcut")).accessibilityLabel(L.t("Clear shortcut"))
                }
                Spacer()
            }
            if let n = shortcutNote {
                Text(n.text).font(.caption).foregroundStyle(n.isError ? Color.red : Color.orange)
            } else {
                Text(L.t("Try ⌃⌥ or ⌃⌥⌘ plus a key.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// What is wrong with `c` for this profile: another profile's shortcut, a reserved ⌘ combo, or a clash with macOS.
    func shortcutIssue(_ c: KeyCombo) -> HotKeys.Issue? {
        HotKeys.issue(for: c, profileID: profile.id, in: app.store.profiles,
                      systemTaken: { SystemHotKeys.isTaken($0) })
    }

    func note(for issue: HotKeys.Issue?, combo c: KeyCombo? = nil) -> (text: String, isError: Bool)? {
        switch issue {
        case .otherProfile(let n): return (L.t("Already used by “%@”. Pick another shortcut.", n), true)
        case .appShortcut: return (HotKeys.reservedMessage(c ?? KeyCombo(keyCode: 0, modifiers: 0)), true)
        case .macOS: return (L.t("macOS already uses this shortcut, so it may not work."), false)
        case nil: return nil
        }
    }

    func evaluateShortcut(_ c: KeyCombo) { shortcutNote = note(for: shortcutIssue(c), combo: c) }

    /// A recorded combo: another profile's, or a reserved plain-⌘ shortcut, is refused (the old one stays).
    /// A clash with macOS only warns. A failure to register is not shown here.
    func recordShortcut(_ c: KeyCombo) {
        let issue = shortcutIssue(c)
        shortcutNote = note(for: issue, combo: c)
        if issue?.blocks == true { NSSound.beep(); return }
        profile.shortcut = c
    }

    /// Ends any text-field edit so a half-typed X/Y lands in `profile`, then runs `action` on the next turn
    /// (SwiftUI may write the binding just after the field resigns).
    func commitEdits(_ action: @escaping () -> Void) {
        NSApp.keyWindow?.makeFirstResponder(nil)
        DispatchQueue.main.async(execute: action)
    }

    func save() { commitEdits(saveNow) }

    func saveNow() {
        // never save a shortcut another profile has, or a reserved plain-⌘ combo, if one slipped through: the stored one stays
        let stored = app.store.profiles.first { $0.id == profile.id }?.shortcut
        if let c = profile.shortcut, HotKeys.owner(of: c, excluding: profile.id, in: app.store.profiles) != nil || HotKeys.isReservedCommand(c) {
            profile.shortcut = stored
            if let s = stored { evaluateShortcut(s) } else { shortcutNote = nil }
        }
        if let i = app.store.profiles.firstIndex(where: { $0.id == profile.id }) { app.store.profiles[i] = profile }
        // and apply it, when its displays are the ones connected; another desk's profile is only saved
        if GuidePreview.canShow(profile) { app.apply(profile, manual: true) }
        if guidesOn { GuidePreview.saved() }
    }

    /// Selects the next (+1) or previous (-1) display in order, wrapping; with none selected, the first or last.
    func cycleDisplay(_ by: Int) {
        let ds = profile.displays
        guard !ds.isEmpty else { return }
        let i = ds.firstIndex { $0.key == selected }.map { ($0 + by + ds.count) % ds.count } ?? (by > 0 ? 0 : ds.count - 1)
        selected = ds[i].key
        canvasFocused = true
    }

    /// Scale and offset that fit every display into the canvas, whatever its coordinates
    /// (a display left of or above the main one has negative x or y).
    struct Fit { var scale: CGFloat; var ox: CGFloat; var oy: CGFloat }

    func fit(in size: CGSize) -> Fit {
        let ds = profile.displays
        guard !ds.isEmpty else { return Fit(scale: 0.1, ox: 0, oy: 0) }
        let minX = CGFloat(ds.map(\.x).min()!), minY = CGFloat(ds.map(\.y).min()!)
        let maxX = CGFloat(ds.map { $0.x + $0.width }.max()!), maxY = CGFloat(ds.map { $0.y + $0.height }.max()!)
        let pad: CGFloat = 24
        let scale = max(0.01, min((size.width - 2 * pad) / max(1, maxX - minX), (size.height - 2 * pad) / max(1, maxY - minY)))
        return Fit(scale: scale,
                   ox: (size.width - (maxX - minX) * scale) / 2 - minX * scale,
                   oy: (size.height - (maxY - minY) * scale) / 2 - minY * scale)
    }

    func tile(_ d: DisplayConfig, _ f: Fit) -> some View {
        let b = dragBox[d.key] ?? Arrangement.Box(x: d.x, y: d.y, w: d.width, h: d.height)
        let w = CGFloat(b.w) * f.scale, h = CGFloat(b.h) * f.scale
        let x: CGFloat = f.ox + CGFloat(b.x) * f.scale
        let y: CGFloat = f.oy + CGFloat(b.y) * f.scale
        return RoundedRectangle(cornerRadius: 4)
            .fill(selected == d.key ? Color.accentColor.opacity(0.35) : Color.blue.opacity(0.2))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(d.isMain ? Color.orange : Color.accentColor, lineWidth: d.isMain ? 3 : 1))
            .overlay(Text(d.name + (d.isMain ? " ★" : "") + (d.degrees != 0 ? " \u{21BB}\(d.degrees)°" : "")).foregroundStyle(.primary).font(.caption).multilineTextAlignment(.center).padding(2))
            .frame(width: w, height: h)
            .offset(x: x, y: y)
            .gesture(DragGesture()
                .onChanged { v in selected = d.key; canvasFocused = true; dragBox[d.key] = placed(d, moved: v.translation, f) }
                .onEnded { v in
                    if let p = placed(d, moved: v.translation, f), let i = profile.displays.firstIndex(where: { $0.key == d.key }) {
                        profile.displays[i].x = p.x; profile.displays[i].y = p.y
                    }
                    dragBox[d.key] = nil
                })
            .onTapGesture { selected = d.key; canvasFocused = true }
    }

    /// Where display `d` lands when dragged by `t` canvas points: next to another display, never over one,
    /// edges lining up within 12 canvas points (`exact`: no lining up, for typed positions). A mirrored display sits on its source and does not move.
    func placed(_ d: DisplayConfig, moved t: CGSize, _ f: Fit, exact: Bool = false) -> Arrangement.Box? {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        guard d.mirrorOf == nil, let i = free.firstIndex(where: { $0.key == d.key }) else { return nil }
        let boxes = free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }
        let dx = Int((t.width / f.scale).rounded()), dy = Int((t.height / f.scale).rounded())
        return Arrangement.place(i, x: d.x + dx, y: d.y + dy, in: boxes, tolerance: exact ? 0 : Int(12 / f.scale))
    }

    /// After a resolution change the display may overlap a neighbour: move it to the nearest free spot.
    func reattach(_ i: Int) {
        let d = profile.displays[i]
        guard let p = placed(d, moved: .zero, Fit(scale: 1, ox: 0, oy: 0), exact: true) else { return }
        profile.displays[i].x = p.x; profile.displays[i].y = p.y
    }

    /// Turns display `i` to `degrees`. A quarter turn swaps its width and height around its centre, then it
    /// moves to the nearest free spot if it now overlaps a neighbour.
    func rotate(_ i: Int, to degrees: Int) {
        let was = profile.displays[i]
        guard degrees != was.degrees else { return }
        // the guide can't show a rotation that isn't on the screens yet: turn it off (unsaved moves go back)
        if guidesOn { GuidePreview.stop(); guidesOn = false }
        profile.displays[i].rotation = degrees
        if profile.displays[i].isSideways != was.isSideways {
            let d = profile.displays[i]
            profile.displays[i].width = was.height; profile.displays[i].height = was.width
            profile.displays[i].x = d.x + (was.width - was.height) / 2
            profile.displays[i].y = d.y + (was.height - was.width) / 2
            reattach(i)
        }
    }

    /// Moves the selected display by (`dx`, `dy`) points (up to `steps` of them, stopping at a block) if it stays touching and overlaps nothing; else a beep.
    func nudgeSelected(_ dx: Int, _ dy: Int, steps: Int = 1) {
        guard let k = selected else { return }
        let free = profile.displays.filter { $0.mirrorOf == nil }
        guard let i = free.firstIndex(where: { $0.key == k }), let j = profile.displays.firstIndex(where: { $0.key == k }),
              let b = Arrangement.slide(i, dx: dx, dy: dy, steps: steps, in: free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) })
        else { NSSound.beep(); return }
        profile.displays[j].x = b.x; profile.displays[j].y = b.y
    }

    /// X or Y of display `i`, counted from the main display's top-left as System Settings does. A typed value
    /// lands on the nearest spot that touches another display and overlaps none.
    func position(_ i: Int, x: Bool) -> Binding<Int> {
        let main = profile.displays.first(where: \.isMain) ?? profile.displays[i]
        return Binding(
            get: { x ? profile.displays[i].x - main.x : profile.displays[i].y - main.y },
            set: { v in
                let d = profile.displays[i]
                let want = x ? (v + main.x - d.x, 0) : (0, v + main.y - d.y)
                guard let p = placed(d, moved: CGSize(width: want.0, height: want.1), Fit(scale: 1, ox: 0, oy: 0), exact: true) else { return }
                profile.displays[i].x = p.x; profile.displays[i].y = p.y
            })
    }

    func detail(_ i: Int) -> some View {
        let d = profile.displays[i]
        let id = DisplayManager.keys().first(where: { $0.1 == d.key })?.0
        let modes = id.map { DisplayManager.modes(for: $0) } ?? []
        // modes are listed unrotated; a sideways display shows its size swapped back
        let cur = d.isSideways ? DisplayMode(width: d.height, height: d.width, refresh: d.refresh)
                               : DisplayMode(width: d.width, height: d.height, refresh: d.refresh)
        return VStack(alignment: .leading) {
            Text(d.name).font(.headline)
            if d.mirrorOf == nil {
                HStack(spacing: 6) {
                    Text(L.t("Position"))
                    Text("X").foregroundStyle(.secondary)
                    TextField("X", value: position(i, x: true), format: .number).frame(width: 64)
                    Stepper("X", onIncrement: { selected = d.key; nudgeSelected(1, 0) }, onDecrement: { selected = d.key; nudgeSelected(-1, 0) }).labelsHidden()
                    Text("Y").foregroundStyle(.secondary).padding(.leading, 8)
                    TextField("Y", value: position(i, x: false), format: .number).frame(width: 64)
                    Stepper("Y", onIncrement: { selected = d.key; nudgeSelected(0, 1) }, onDecrement: { selected = d.key; nudgeSelected(0, -1) }).labelsHidden()
                }
                .environment(\.layoutDirection, .leftToRight)
                Text(L.t("Arrow keys move the selected display 1 pt, Shift+arrow 10 pt. It only slides along the edge it shares."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle(L.t("Main display"), isOn: Binding(get: { profile.displays[i].isMain }, set: { on in
                if on { for j in profile.displays.indices { profile.displays[j].isMain = (j == i) } } }))
            if !modes.isEmpty {
                Picker(L.t("Resolution"), selection: Binding(get: { cur }, set: {
                    let sideways = profile.displays[i].isSideways
                    profile.displays[i].width = sideways ? $0.height : $0.width
                    profile.displays[i].height = sideways ? $0.width : $0.height
                    profile.displays[i].refresh = $0.refresh
                    reattach(i)
                })) {
                    ForEach(modes) { Text($0.label).tag($0) }
                    if !modes.contains(cur) { Text(cur.label).tag(cur) }
                }
            } else { Text(L.t("Display not connected – can't change resolution")).font(.caption).foregroundStyle(.secondary) }
            if DisplayManager.canRotateDisplays {
                Picker(L.t("Rotation"), selection: Binding(get: { profile.displays[i].degrees }, set: { rotate(i, to: $0) })) {
                    ForEach([0, 90, 180, 270], id: \.self) { Text("\($0)°").tag($0) }
                }
            }
            Picker(L.t("Mirror of"), selection: Binding(get: { profile.displays[i].mirrorOf ?? "" }, set: {
                profile.displays[i].mirrorOf = $0.isEmpty ? nil : $0 })) {
                Text(L.t("None")).tag("")
                ForEach(profile.displays.filter { $0.key != d.key }) { Text($0.name).tag($0.key) }
            }
        }
    }
}
