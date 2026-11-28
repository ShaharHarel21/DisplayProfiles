import SwiftUI

struct EditorView: View {
    @EnvironmentObject var app: AppController
    @State var profile: Profile
    @State private var selected: String?
    @State private var dragBox: [String: Arrangement.Box] = [:]   // where a display sits while it is dragged

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L.t("Profile name"), text: $profile.name).textFieldStyle(.roundedBorder)
            Text(L.t("Drag displays to arrange them. Edges snap together.")).font(.caption).foregroundStyle(.secondary)
            GeometryReader { geo in
                let f = fit(in: geo.size)
                ZStack(alignment: .topLeading) {
                    ForEach(profile.displays) { d in tile(d, f) }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .frame(height: 280)
            .background(Color.secondary.opacity(0.08)).cornerRadius(8)
            .environment(\.layoutDirection, .leftToRight) // physical layout is never mirrored
            if let k = selected, let i = profile.displays.firstIndex(where: { $0.key == k }) {
                detail(i)
            } else { Text(L.t("Select a display to edit")).foregroundStyle(.secondary) }
            HStack {
                Button { app.apply(profile) } label: { Label(L.t("Apply now"), systemImage: "play.fill") }
                Menu {
                    Button(L.t("Align tops")) { autoAlign(.top) }
                    Button(L.t("Align centers")) { autoAlign(.center) }
                    Button(L.t("Align bottoms")) { autoAlign(.bottom) }
                } label: { Label(L.t("Auto align"), systemImage: "align.vertical.center") }
                .fixedSize()
                .disabled(profile.displays.filter { $0.mirrorOf == nil }.count < 2)
                .help(L.t("Lines each display up with its neighbour, starting from the main display. Displays above or below are centred."))
                Button { align() } label: { Label(L.t("Align with guide lines…"), systemImage: "ruler") }
                    .disabled(selected == nil || !AlignmentHelper.canAlign(profile))
                    .help(L.t("Connect this profile's displays and select one to align it."))
                Spacer()
                Button(L.t("Save")) {
                    if let i = app.store.profiles.firstIndex(where: { $0.id == profile.id }) { app.store.profiles[i] = profile }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding().frame(minWidth: 560, minHeight: 520)
        .environment(\.layoutDirection, L.direction)
    }

    /// Lines every display up with its neighbour (Arrangement.autoAlign); saved like any other edit.
    func autoAlign(_ edge: Arrangement.Edge) {
        let free = profile.displays.indices.filter { profile.displays[$0].mirrorOf == nil }
        let boxes = free.map { i in let d = profile.displays[i]; return Arrangement.Box(x: d.x, y: d.y, w: d.width, h: d.height) }
        let root = free.firstIndex { profile.displays[$0].isMain } ?? 0
        for (k, b) in Arrangement.autoAlign(boxes, root: root, edge: edge).enumerated() {
            profile.displays[free[k]].x = b.x; profile.displays[free[k]].y = b.y
        }
    }

    /// Shows guide lines on the real screens and lets the arrow keys nudge the selected display;
    /// a kept result lands in this editor, to be saved like any other change.
    func align() {
        guard let k = selected else { return }
        let edited = $profile
        AlignmentHelper.start(profile, moving: k) { if let p = $0 { edited.wrappedValue = p } }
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
            .overlay(Text(d.name + (d.isMain ? " ★" : "")).foregroundStyle(.primary).font(.caption).multilineTextAlignment(.center).padding(2))
            .frame(width: w, height: h)
            .offset(x: x, y: y)
            .gesture(DragGesture()
                .onChanged { v in selected = d.key; dragBox[d.key] = placed(d, moved: v.translation, f) }
                .onEnded { v in
                    if let p = placed(d, moved: v.translation, f), let i = profile.displays.firstIndex(where: { $0.key == d.key }) {
                        profile.displays[i].x = p.x; profile.displays[i].y = p.y
                    }
                    dragBox[d.key] = nil
                })
            .onTapGesture { selected = d.key }
    }

    /// Where display `d` lands when dragged by `t` canvas points: next to another display, never over one,
    /// edges lining up within 12 canvas points. A mirrored display sits on its source and does not move.
    func placed(_ d: DisplayConfig, moved t: CGSize, _ f: Fit) -> Arrangement.Box? {
        let free = profile.displays.filter { $0.mirrorOf == nil }
        guard d.mirrorOf == nil, let i = free.firstIndex(where: { $0.key == d.key }) else { return nil }
        let boxes = free.map { Arrangement.Box(x: $0.x, y: $0.y, w: $0.width, h: $0.height) }
        let dx = Int((t.width / f.scale).rounded()), dy = Int((t.height / f.scale).rounded())
        return Arrangement.place(i, x: d.x + dx, y: d.y + dy, in: boxes, tolerance: Int(12 / f.scale))
    }

    /// After a resolution change the display may overlap a neighbour: move it to the nearest free spot.
    func reattach(_ i: Int) {
        let d = profile.displays[i]
        guard let p = placed(d, moved: .zero, Fit(scale: 1, ox: 0, oy: 0)) else { return }
        profile.displays[i].x = p.x; profile.displays[i].y = p.y
    }

    func detail(_ i: Int) -> some View {
        let d = profile.displays[i]
        let id = DisplayManager.keys().first(where: { $0.1 == d.key })?.0
        let modes = id.map { DisplayManager.modes(for: $0) } ?? []
        let cur = DisplayMode(width: d.width, height: d.height, refresh: d.refresh)
        return VStack(alignment: .leading) {
            Text(d.name).font(.headline)
            Toggle(L.t("Main display"), isOn: Binding(get: { profile.displays[i].isMain }, set: { on in
                if on { for j in profile.displays.indices { profile.displays[j].isMain = (j == i) } } }))
            if !modes.isEmpty {
                Picker(L.t("Resolution"), selection: Binding(get: { cur }, set: {
                    profile.displays[i].width = $0.width; profile.displays[i].height = $0.height; profile.displays[i].refresh = $0.refresh
                    reattach(i)
                })) {
                    ForEach(modes) { Text($0.label).tag($0) }
                    if !modes.contains(cur) { Text(cur.label).tag(cur) }
                }
            } else { Text(L.t("Display not connected – can't change resolution")).font(.caption).foregroundStyle(.secondary) }
            Picker(L.t("Mirror of"), selection: Binding(get: { profile.displays[i].mirrorOf ?? "" }, set: {
                profile.displays[i].mirrorOf = $0.isEmpty ? nil : $0 })) {
                Text(L.t("None")).tag("")
                ForEach(profile.displays.filter { $0.key != d.key }) { Text($0.name).tag($0.key) }
            }
        }
    }
}
