import SwiftUI

struct EditorView: View {
    @EnvironmentObject var app: AppController
    @State var profile: Profile
    @State private var selected: String?
    @State private var drag: [String: CGSize] = [:]
    private let scale: CGFloat = 0.1

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L.t("Profile name"), text: $profile.name).textFieldStyle(.roundedBorder)
            Text(L.t("Drag displays to arrange them. Edges snap together.")).font(.caption).foregroundStyle(.secondary)
            GeometryReader { _ in
                ZStack(alignment: .topLeading) {
                    ForEach(profile.displays) { d in tile(d) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color.secondary.opacity(0.08)).cornerRadius(8)
                .environment(\.layoutDirection, .leftToRight) // physical layout is never mirrored
            }.frame(height: 280)
            if let k = selected, let i = profile.displays.firstIndex(where: { $0.key == k }) {
                detail(i)
            } else { Text(L.t("Select a display to edit")).foregroundStyle(.secondary) }
            HStack {
                Button { app.apply(profile) } label: { Label(L.t("Apply now"), systemImage: "play.fill") }
                Spacer()
                Button(L.t("Save")) {
                    if let i = app.store.profiles.firstIndex(where: { $0.id == profile.id }) { app.store.profiles[i] = profile }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding().frame(minWidth: 560, minHeight: 520)
        .environment(\.layoutDirection, L.direction)
    }

    func origin(_ d: DisplayConfig) -> CGPoint {
        let off = drag[d.key] ?? .zero
        return CGPoint(x: 150 + CGFloat(d.x) * scale + off.width, y: 100 + CGFloat(d.y) * scale + off.height)
    }

    func tile(_ d: DisplayConfig) -> some View {
        let w = CGFloat(d.width) * scale, h = CGFloat(d.height) * scale
        let o = origin(d)
        return RoundedRectangle(cornerRadius: 4)
            .fill(selected == d.key ? Color.accentColor.opacity(0.35) : Color.blue.opacity(0.2))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(d.isMain ? Color.orange : Color.accentColor, lineWidth: d.isMain ? 3 : 1))
            .overlay(Text(d.name + (d.isMain ? " ★" : "")).foregroundStyle(.primary).font(.caption).multilineTextAlignment(.center).padding(2))
            .frame(width: w, height: h)
            .offset(x: o.x, y: o.y)
            .gesture(DragGesture()
                .onChanged { drag[d.key] = $0.translation; selected = d.key }
                .onEnded { v in
                    if let i = profile.displays.firstIndex(where: { $0.key == d.key }) {
                        profile.displays[i].x += Int(v.translation.width / scale / 10) * 10
                        profile.displays[i].y += Int(v.translation.height / scale / 10) * 10
                        snap(i)
                    }
                    drag[d.key] = nil
                })
            .onTapGesture { selected = d.key }
    }

    /// Snap edges to neighbours (within 40pt) so displays stay adjacent.
    func snap(_ i: Int) {
        var m = profile.displays[i]
        for (j, o) in profile.displays.enumerated() where j != i {
            if abs(m.x - (o.x + o.width)) < 40 { m.x = o.x + o.width }
            if abs((m.x + m.width) - o.x) < 40 { m.x = o.x - m.width }
            if abs(m.y - o.y) < 40 { m.y = o.y }
            if abs(m.y - (o.y + o.height)) < 40 { m.y = o.y + o.height }
            if abs((m.y + m.height) - o.y) < 40 { m.y = o.y - m.height }
        }
        profile.displays[i] = m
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
