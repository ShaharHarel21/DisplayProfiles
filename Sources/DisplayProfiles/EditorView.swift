import SwiftUI

struct EditorView: View {
    @EnvironmentObject var app: AppController
    @ObservedObject private var hotKeys = HotKeyCenter.shared
    @State var profile: Profile
    @State private var selected: String?
    @State private var dragBox: [String: Arrangement.Box] = [:]   // where a display sits while it is dragged
    @FocusState private var canvasFocused: Bool
    @State private var guidesOn = false
    /// shortcut: guide lines are switched off for 2.0 (button, ⌘G and drawing); set true to bring them back.
    static let guideLinesAvailable = false
    @State private var shortcutNote: (text: String, isError: Bool)?   // why the shortcut was refused, or a warning about it

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                header
                stage
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
            Form {
                Section { shortcutRow } header: { Text(L.t("Profile")) }
                if let k = selected, let i = profile.displays.firstIndex(where: { $0.key == k }) {
                    detail(i)
                } else {
                    Section { Text(L.t("Select a display to edit")).foregroundStyle(.secondary) } header: { Text(L.t("Display")) }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)   // one window background behind the stage and the form
            Divider()
            actionBar.padding(.horizontal, 20).padding(.vertical, Theme.spacing)
        }
        .frame(minWidth: 580, minHeight: 600)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Theme.accent)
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
        .onAppear {
            if let c = profile.shortcut { evaluateShortcut(c) }
            prepareDesk()
            if onDesk && Self.guideLinesAvailable { guidesOn = true }   // on the desk drawing the line is the point of it
        }
    }

    /// True when the stage shows the real-size desk drawing: every display has a real size and a place on it.
    /// Otherwise (a display that never reported its size) it shows the macOS arrangement in points.
    var onDesk: Bool {
        Desk.usable(profile.displays) && profile.displays.allSatisfy { $0.mirrorOf != nil || $0.deskX != nil }
    }

    /// A display's box on the stage: tenths of a millimetre on the desk drawing, else points.
    func box(_ d: DisplayConfig) -> Arrangement.Box {
        if onDesk, let r = Desk.deskRect(d) { return Desk.box(r) }
        return Arrangement.Box(x: d.x, y: d.y, w: d.width, h: d.height)
    }

    /// Fills in what the desk drawing needs: real sizes from the displays connected now (for profiles saved
    /// before 2.0), then a place on the desk worked out from the macOS arrangement when there is none yet.
    func prepareDesk() {
        var ds = profile.displays
        let live = Dictionary(DisplayManager.captureCurrent().map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for i in ds.indices where ds[i].mmWidth == nil {
            guard let l = live[ds[i].key], let w = l.mmWidth, let h = l.mmHeight else { continue }
            let swap = (ds[i].width > ds[i].height) != (w > h)   // as the profile has the screen standing
            ds[i].mmWidth = swap ? h : w; ds[i].mmHeight = swap ? w : h
        }
        if Desk.usable(ds), ds.contains(where: { $0.mirrorOf == nil && $0.deskX == nil }) { ds = Desk.placeFromPoints(ds) }
        if ds != profile.displays { profile.displays = ds }
    }

    /// Puts display `k` at `b` (stage units), where it was dragged. Otherwise it is its place in macOS; on the desk
    /// drawing see `dragged`.
    func move(_ k: String, to b: Arrangement.Box) {
        guard let i = profile.displays.firstIndex(where: { $0.key == k }) else { return }
        if onDesk {
            profile.displays = dragged(k, to: b)
        } else {
            profile.displays[i].x = b.x; profile.displays[i].y = b.y
        }
    }

    /// The displays with `k` moved to `b` on the desk drawing. macOS follows: every display's points are worked out
    /// again so the cursor crosses each edge on the line through `k`'s middle without a jump (`Desk.arrange`). With
    /// the middle lines of two displays meeting, their centres line up on the desk and in macOS.
    func dragged(_ k: String, to b: Arrangement.Box) -> [DisplayConfig] {
        var ds = profile.displays
        guard let i = ds.firstIndex(where: { $0.key == k }) else { return ds }
        ds[i].deskX = Double(b.x) / 10; ds[i].deskY = Double(b.y) / 10
        return Desk.arrange(ds, through: k)
    }

    /// The profile's name, set large and edited in place, and whether its displays are the ones connected now.
    var header: some View {
        let connected = app.canApply(profile)
        return VStack(alignment: .leading, spacing: 4) {
            TextField(L.t("Profile name"), text: $profile.name)
                .textFieldStyle(.plain).font(.title2.bold())
            Label {
                Text(connected ? L.t("Its displays are connected") : L.t("Its displays aren't connected"))
            } icon: {
                Image(systemName: connected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(connected ? Theme.accent : Color.secondary)
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }

    /// The layout, to scale, on a quiet stage: drag a display, or select it and use the arrow keys.
    var stage: some View {
        VStack(alignment: .leading, spacing: Theme.tightSpacing) {
            GeometryReader { geo in
                let f = fit(in: geo.size)
                ZStack(alignment: .topLeading) {
                    ForEach(profile.displays) { d in tile(d, f) }
                    if guidesOn { guide(f) }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .frame(height: 250)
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
            .background(RoundedRectangle(cornerRadius: Theme.corner).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Color(nsColor: .separatorColor)))
            .environment(\.layoutDirection, .leftToRight) // physical layout is never mirrored
            Text(onDesk ? L.t("Drawn at real size. Drag a display (or use the arrow keys) to where it sits on your desk: macOS follows, so the cursor crosses between displays without a jump.")
                        : L.t("Drag displays to arrange them. Edges snap together."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Guide lines on the leading side; Apply changes and Save, the main action, on the trailing side.
    var actionBar: some View {
        HStack {
            if Self.guideLinesAvailable {
                Toggle(isOn: $guidesOn) { Label(L.t("Guide lines"), systemImage: "ruler") }
                    .toggleStyle(.button)
                    .keyboardShortcut("g")
                    .help(L.t("Draws a line through the middle of each display. Drag one until its line meets its neighbour's to line up their centres.") + " \u{2066}(⌘G)\u{2069}")
            }
            Spacer()
            Button { commitEdits { app.apply(profile, manual: true) } } label: {
                Label(L.t("Apply changes"), systemImage: "play.fill")
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!app.canApply(profile))   // its displays are not the ones connected now
            .help(L.t("Apply changes") + " \u{2066}(⌘↩)\u{2069}")
            Button(L.t("Save")) { save() }
                .buttonStyle(.borderedProminent)
                .tint(Theme.button)
                .keyboardShortcut(.defaultAction)
                .help(L.t("Saves the profile and applies it when its displays are connected.") + " \u{2066}(⌘S)\u{2069}")
        }
    }

    /// "Shortcut": record a key combo that applies this profile from anywhere. Saved with the profile (⌘S).
    var shortcutRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(L.t("Shortcut")) {
                HStack(spacing: Theme.tightSpacing) {
                    if profile.shortcut != nil {
                        Button { profile.shortcut = nil; shortcutNote = nil } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.borderless).foregroundStyle(.secondary)
                            .help(L.t("Clear shortcut")).accessibilityLabel(L.t("Clear shortcut"))
                    }
                    ShortcutField(combo: profile.shortcut, inactive: hotKeys.isInactive(profile.id),
                                  onRecord: recordShortcut) { hint in
                        shortcutNote = hint.map { ($0, false) }
                    }
                    .frame(width: 160)
                    .help(hotKeys.isInactive(profile.id)
                          ? L.t("This shortcut couldn't be turned on. Another app may be using it.")
                          : L.t("Click, then press the keys. Esc cancels. It needs ⌘, ⌥ or ⌃."))
                }
            }
            if let n = shortcutNote {
                // the colour sits on the symbol; orange or red small text would be too faint to read
                Label {
                    Text(n.text).foregroundStyle(n.isError ? Color.primary : Color.secondary)
                } icon: {
                    Image(systemName: n.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(n.isError ? Color.red : Color.orange)
                }
                .font(.caption)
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
    /// (SwiftUI may write the binding just after the field resigns). With a display selected the layout then has
    /// the focus, so the arrow keys move it without another click.
    func commitEdits(_ action: @escaping () -> Void) {
        if !canvasFocused { NSApp.keyWindow?.makeFirstResponder(nil) }   // with the layout focused no field is being edited
        DispatchQueue.main.async {
            action()
            if selected != nil { canvasFocused = true }
        }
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
        if app.canApply(profile) { app.apply(profile, manual: true) }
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
        let ds = profile.displays.map(box)
        guard !ds.isEmpty else { return Fit(scale: 0.1, ox: 0, oy: 0) }
        let minX = CGFloat(ds.map(\.x).min()!), minY = CGFloat(ds.map(\.y).min()!)
        let maxX = CGFloat(ds.map(\.maxX).max()!), maxY = CGFloat(ds.map(\.maxY).max()!)
        let pad: CGFloat = 24
        let scale = max(0.01, min((size.width - 2 * pad) / max(1, maxX - minX), (size.height - 2 * pad) / max(1, maxY - minY)))
        return Fit(scale: scale,
                   ox: (size.width - (maxX - minX) * scale) / 2 - minX * scale,
                   oy: (size.height - (maxY - minY) * scale) / 2 - minY * scale)
    }

    func tile(_ d: DisplayConfig, _ f: Fit) -> some View {
        let b = dragBox[d.key] ?? box(d)
        let w = CGFloat(b.w) * f.scale, h = CGFloat(b.h) * f.scale
        let x: CGFloat = f.ox + CGFloat(b.x) * f.scale
        let y: CGFloat = f.oy + CGFloat(b.y) * f.scale
        let isSelected = selected == d.key
        let shape = RoundedRectangle(cornerRadius: Theme.tileCorner)
        // a screen: the main one wears the menu bar along its top, as in System Settings; the selected one is blue
        return ZStack(alignment: .top) {
            shape.fill(isSelected ? Theme.accent.opacity(0.16) : Color(nsColor: .controlBackgroundColor))
            if d.isMain {
                Rectangle().fill(isSelected ? Theme.accent : Color.primary.opacity(0.35))
                    .frame(height: max(3, h * 0.07))
            }
            VStack(spacing: 2) {
                Text(d.name).font(.caption.weight(.medium)).lineLimit(2)
                Text(verbatim: "\(d.width) × \(d.height)" + (d.degrees != 0 ? "  \(d.degrees)°" : ""))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center).padding(4)
            // with the guide line on, the label drops to the bottom edge so the line doesn't cross it
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: guidesOn ? .bottom : .center)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(isSelected ? Theme.accent : Color(nsColor: .separatorColor), lineWidth: isSelected ? 2 : 1))
        .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
        .padding(1.5)   // touching screens keep a hairline gap, like the logo's tiles
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .frame(width: w, height: h)
            .offset(x: x, y: y)
            .gesture(DragGesture()
                .onChanged { v in selected = d.key; canvasFocused = true; dragBox[d.key] = placed(d, moved: v.translation, f) }
                .onEnded { v in
                    if let p = placed(d, moved: v.translation, f) { move(d.key, to: p) }
                    dragBox[d.key] = nil
                })
            .onTapGesture { selected = d.key; canvasFocused = true }
    }

    /// The guide drawn over the small displays: a line through the middle of each display (across it when it has a
    /// neighbour beside it, down it when one is above or below), moving with it while dragged. Drag a display until its
    /// line meets its neighbour's and their centres line up.
    func guide(_ f: Fit) -> some View {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        let lines = Arrangement.middleLines(free.map { dragBox[$0.key] ?? box($0) }, slack: onDesk ? 2 : 0)
            .map { (CGPoint(x: $0.x1, y: $0.y1), CGPoint(x: $0.x2, y: $0.y2)) }
        return Path { p in
            for (a, b) in lines {
                p.move(to: CGPoint(x: f.ox + a.x * f.scale, y: f.oy + a.y * f.scale))
                p.addLine(to: CGPoint(x: f.ox + b.x * f.scale, y: f.oy + b.y * f.scale))
            }
        }
        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        .allowsHitTesting(false)   // drags and clicks reach the displays underneath
        .accessibilityHidden(true)
    }

    /// Where display `d` lands when dragged by `t` canvas points: next to another display, never over one,
    /// edges lining up within 12 canvas points (`exact`: no lining up, for typed positions). A mirrored display sits on its source and does not move.
    func placed(_ d: DisplayConfig, moved t: CGSize, _ f: Fit, exact: Bool = false) -> Arrangement.Box? {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        guard d.mirrorOf == nil, let i = free.firstIndex(where: { $0.key == d.key }) else { return nil }
        let boxes = free.map(box)
        let dx = Int((t.width / f.scale).rounded()), dy = Int((t.height / f.scale).rounded())
        return Arrangement.place(i, x: boxes[i].x + dx, y: boxes[i].y + dy, in: boxes, tolerance: exact ? 0 : Int(12 / f.scale))
    }

    /// Display `i` in macOS moved to (`x`, `y`) points, or the nearest spot that touches another display and
    /// overlaps none. Nil for a mirrored display.
    func placePoints(_ i: Int, x: Int, y: Int) -> Arrangement.Box? {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        guard let j = free.firstIndex(where: { $0.key == profile.displays[i].key }) else { return nil }
        return Arrangement.place(j, x: x, y: y, in: free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }, tolerance: 0)
    }

    /// After a resolution change or a turn the display may overlap a neighbour, in macOS and on the desk drawing:
    /// move it to the nearest free spot in each.
    func reattach(_ i: Int) {
        let d = profile.displays[i]
        if let p = placePoints(i, x: d.x, y: d.y) { profile.displays[i].x = p.x; profile.displays[i].y = p.y }
        if onDesk, let p = placed(profile.displays[i], moved: .zero, Fit(scale: 1, ox: 0, oy: 0), exact: true) {
            profile.displays[i].deskX = Double(p.x) / 10; profile.displays[i].deskY = Double(p.y) / 10   // the drawing only
        }
    }

    /// Turns display `i` to `degrees`. A quarter turn swaps its width and height around its centre, then it
    /// moves to the nearest free spot if it now overlaps a neighbour. Does nothing while the saved rotation is unknown.
    func rotate(_ i: Int, to degrees: Int) {
        let was = profile.displays[i]
        guard let old = was.rotation, degrees != old else { return }
        profile.displays[i].rotation = degrees
        if profile.displays[i].isSideways != was.isSideways {
            let d = profile.displays[i]
            profile.displays[i].width = was.height; profile.displays[i].height = was.width
            profile.displays[i].x = d.x + (was.width - was.height) / 2
            profile.displays[i].y = d.y + (was.height - was.width) / 2
            if let mw = was.mmWidth, let mh = was.mmHeight {   // the real size turns with it, around its centre
                profile.displays[i].mmWidth = mh; profile.displays[i].mmHeight = mw
                if let x = was.deskX, let y = was.deskY {
                    profile.displays[i].deskX = x + (mw - mh) / 2; profile.displays[i].deskY = y + (mh - mw) / 2
                }
            }
            reattach(i)
        }
    }

    /// Moves the selected display by (`dx`, `dy`) steps (up to `steps` of them, stopping at a block) if it stays
    /// touching and overlaps nothing; else a beep. A step is 1 mm on the desk drawing (and macOS follows), else 1 point.
    func nudgeSelected(_ dx: Int, _ dy: Int, steps: Int = 1) {
        guard let k = selected else { return }
        let free = profile.displays.filter { $0.mirrorOf == nil }
        let unit = onDesk ? 10 : 1   // desk boxes are in tenths of a millimetre
        guard let i = free.firstIndex(where: { $0.key == k }),
              let b = Arrangement.slide(i, dx: dx * unit, dy: dy * unit, steps: steps, in: free.map(box))
        else { NSSound.beep(); return }
        move(k, to: b)
    }

    /// X or Y of display `i`, counted from the main display's top-left as System Settings does. A typed value
    /// lands on the nearest spot that touches another display and overlaps none.
    func position(_ i: Int, x: Bool) -> Binding<Int> {
        let main = profile.displays.first(where: \.isMain) ?? profile.displays[i]
        return Binding(
            get: { x ? profile.displays[i].x - main.x : profile.displays[i].y - main.y },
            set: { v in
                let d = profile.displays[i]
                guard let p = placePoints(i, x: x ? v + main.x : d.x, y: x ? d.y : v + main.y) else { return }
                profile.displays[i].x = p.x; profile.displays[i].y = p.y
            })
    }

    /// Off for a profile saved before rotation was recorded: its width and height may already be those of a
    /// turned screen, so a turn from an assumed 0° could swap them a second time.
    @ViewBuilder
    func rotationPicker(_ i: Int) -> some View {
        let unknown = profile.displays[i].rotation == nil
        Picker(L.t("Rotation"), selection: Binding<Int?>(get: { profile.displays[i].rotation },
                                                         set: { if let r = $0 { rotate(i, to: r) } })) {
            if unknown { Text(verbatim: "–").tag(Int?.none) }
            ForEach([0, 90, 180, 270], id: \.self) { Text("\($0)°").tag(Int?.some($0)) }
        }
        .disabled(unknown)
        if unknown {
            Text(L.t("This profile was saved before rotation was recorded. Save the current layout again to set it."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    func detail(_ i: Int) -> some View {
        let d = profile.displays[i]
        let id = DisplayManager.keys().first(where: { $0.1 == d.key })?.0
        let modes = id.map { DisplayManager.modes(for: $0) } ?? []
        // modes are listed as the screen stands now: swap only when the profile has it turned the other way
        let liveSideways = id.map { [90, 270].contains(DisplayManager.rotation(of: $0)) } ?? false
        let swap = d.isSideways != liveSideways
        let cur = swap ? DisplayMode(width: d.height, height: d.width, refresh: d.refresh)
                       : DisplayMode(width: d.width, height: d.height, refresh: d.refresh)
        return Section {
            if d.mirrorOf == nil && onDesk {
                // set from the drawing, so shown, not typed
                LabeledContent(L.t("Position")) {
                    Text(verbatim: "X \(d.x - (profile.displays.first(where: \.isMain) ?? d).x)   Y \(d.y - (profile.displays.first(where: \.isMain) ?? d).y)")
                        .monospacedDigit()
                }
            } else if d.mirrorOf == nil {
                LabeledContent(L.t("Position")) { HStack(spacing: 6) {
                    Text("X").foregroundStyle(.secondary)
                    TextField("X", value: position(i, x: true), format: .number).frame(width: 64)
                    Stepper("X", onIncrement: { selected = d.key; nudgeSelected(1, 0) }, onDecrement: { selected = d.key; nudgeSelected(-1, 0) }).labelsHidden()
                    Text("Y").foregroundStyle(.secondary).padding(.leading, 8)
                    TextField("Y", value: position(i, x: false), format: .number).frame(width: 64)
                    Stepper("Y", onIncrement: { selected = d.key; nudgeSelected(0, 1) }, onDecrement: { selected = d.key; nudgeSelected(0, -1) }).labelsHidden()
                }
                .environment(\.layoutDirection, .leftToRight) }
            }
            Toggle(L.t("Main display"), isOn: Binding(get: { profile.displays[i].isMain }, set: { on in
                if on { for j in profile.displays.indices { profile.displays[j].isMain = (j == i) } } }))
            if !modes.isEmpty {
                Picker(L.t("Resolution"), selection: Binding(get: { cur }, set: {
                    profile.displays[i].width = swap ? $0.height : $0.width
                    profile.displays[i].height = swap ? $0.width : $0.height
                    profile.displays[i].refresh = $0.refresh
                    reattach(i)
                })) {
                    ForEach(modes) { Text($0.label).tag($0) }
                    if !modes.contains(cur) { Text(cur.label).tag(cur) }
                }
            } else {
                LabeledContent(L.t("Resolution")) {
                    Text(L.t("Display not connected – can't change resolution")).foregroundStyle(.secondary)
                }
            }
            if DisplayManager.canRotateDisplays { rotationPicker(i) }
            Picker(L.t("Mirror of"), selection: Binding(get: { profile.displays[i].mirrorOf ?? "" }, set: {
                profile.displays[i].mirrorOf = $0.isEmpty ? nil : $0
                prepareDesk() })) {   // a display that stops mirroring needs a place on the desk
                Text(L.t("None")).tag("")
                ForEach(profile.displays.filter { $0.key != d.key }) { Text($0.name).tag($0.key) }
            }
        } header: {
            Text(d.name)
        } footer: {
            if d.mirrorOf == nil {
                Text(onDesk ? L.t("Arrow keys move the selected display 1 mm, Shift+arrow 10 mm, and macOS follows.")
                            : L.t("Arrow keys move the selected display 1 pt, Shift+arrow 10 pt. It only slides along the edge it shares."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
