import PhotosUI
import SwiftUI

enum InspectorTab: String, CaseIterable, Identifiable {
    case frame = "Frame", layout = "Layout", background = "Background", shadow = "Shadow", export = "Export"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .frame: "iphone.gen3"
        case .background: "paintpalette"
        case .shadow: "shadow"
        case .layout: "square.dashed"
        case .export: "square.and.arrow.up"
        }
    }
}

struct InspectorPanel: View {
    @Binding var tab: InspectorTab
    let actions: ExportActions
    var showsTabs = true
    var compactInspector = false
    @Namespace private var pill

    var body: some View {
        #if os(macOS)
        GeometryReader { geo in
            VStack(spacing: 0) {
                tabs
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .frame(height: max(geo.size.height - tabBarBlockHeight, 0), alignment: .top)
                    .clipped()
            }
            .clipped()
        }
        .background(Theme.panel)
        #else
        VStack(spacing: 0) {
            if showsTabs { tabs }
            content
                .frame(maxHeight: .infinity)
        }
        .background(Theme.panel)
        #endif
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(Array(InspectorTab.allCases.enumerated()), id: \.element) { index, t in
                let selected = tab == t
                Button {
                    withAnimation(.snappy(duration: 0.24)) { tab = t }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: t.icon)
                            .font(.system(size: tabIconSize, weight: Theme.controlIconWeight))
                        if selected {
                            Text(t.rawValue)
                                .font(.system(size: tabLabelSize, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                                .fixedSize()
                                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                        }
                    }
                    .padding(.horizontal, selected ? 12 : 0)
                    .frame(maxWidth: selected ? nil : .infinity, minHeight: tabHeight)
                    .foregroundStyle(selected ? Color.white : Theme.ink.opacity(0.5))
                    .background {
                        if selected {
                            Capsule().fill(Theme.accent).matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
                #if os(macOS)
                .help("\(t.rawValue) inspector (⌘\(index + 1))")
                #endif
            }
        }
        .padding(4)
        .background(Theme.ink.opacity(0.06), in: Capsule())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(height: tabBarBlockHeight)
        // Keep the tabs above the flexible Form in the hit-testing order.
        .zIndex(1)
    }

    private var content: some View {
        Group {
            switch tab {
            case .frame: FrameInspector()
            case .background: BackgroundInspector(compact: compactInspector)
            case .shadow: ShadowInspector()
            case .layout: LayoutInspector()
            case .export: ExportInspector(actions: actions)
            }
        }
        // Dense, pro rows on a warm panel instead of stock Settings styling.
        .scrollContentBackground(.hidden)
        #if os(macOS)
        .controlSize(.small)
        .font(.system(size: 12))
        #else
        .listSectionSpacing(.compact)
        .environment(\.defaultMinListRowHeight, 38)
        #endif
        #if os(macOS)
        .clipped()
        .defaultScrollAnchor(.top)
        #else
        .contentMargins(.top, 0, for: .scrollContent)
        #endif
        .font(.subheadline)
    }

    #if os(macOS)
    private var tabIconSize: CGFloat { 12 }
    private var tabLabelSize: CGFloat { 11.5 }
    private var tabHeight: CGFloat { 28 }
    private var tabBarBlockHeight: CGFloat { 52 }
    #else
    private var tabIconSize: CGFloat { 14 }
    private var tabLabelSize: CGFloat { 13 }
    private var tabHeight: CGFloat { 36 }
    private var tabBarBlockHeight: CGFloat { 60 }
    #endif
}

// MARK: - Shared controls

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: (Double) -> String = { String(format: "%.0f%%", $0 * 100) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value)).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: $value, in: range)
        }
    }
}

struct Swatch: View {
    let color: Color
    let selected: Bool
    var size: CGFloat = 26
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
            .padding(3)
            .overlay(Circle().strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2.5))
    }
}

// MARK: - Frame

struct FrameInspector: View {
    @Environment(ShotMatDocument.self) private var doc

    var body: some View {
        @Bindable var doc = doc
        Form {
            if let index = doc.selectedIndex {
                let shot = doc.screenshots[index]
                let matches = FrameMatcher.matches(for: shot.pixelSize)
                // Tier 1: identity, on the panel itself (not a card): what's selected and where it sits.
                Section {
                    VStack(alignment: .leading, spacing: Theme.Space.md) {
                        FrameHeader(shot: shot)
                        if doc.screenshots.count > 1 {
                            ScreenshotActions(shot: shot, index: index)
                        }
                    }
                    .listRowBackground(Color.clear)
                    // Leading inset matches the section titles below, so the column has one left edge.
                    .listRowInsets(EdgeInsets(top: Theme.Space.sm, leading: Theme.Space.md + Theme.Space.xs,
                                              bottom: Theme.Space.sm, trailing: Theme.Space.md + Theme.Space.xs))
                }
                // The hinge angle isn't recorded in a screenshot, so Duo frames get a posture toggle.
                if let id = shot.frame.deviceID, let spec = DeviceCatalog.spec(id), spec.isDuo {
                    Section {
                        DuoPostureToggle(shot: shot)
                    } header: {
                        SectionTitle("Duo Posture")
                    } footer: {
                        Text("A screenshot can’t tell how the Duo was held. Pick the posture to draw.")
                    }
                }
                // Tier 2: the options for that frame, with the bulk action in the title.
                Section {
                    selectedOptions(shot: shot)
                } header: {
                    HStack {
                        SectionTitle(shot.frame.deviceID != nil ? "Color" : "Options")
                        Spacer()
                        if doc.screenshots.count > 1 {
                            Button { doc.applyFrameToAll(shot.frame) } label: {
                                Label("Apply to all", systemImage: "square.on.square")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .labelStyle(.titleAndIcon)
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(Theme.accent)
                            .textCase(nil)
                        }
                    }
                }
                if !matches.exact.isEmpty {
                    Section(header: SectionTitle("Exact Resolution Matches")) {
                        ForEach(matches.exact) { deviceRow($0, shot: shot, showResolution: false) }
                    }
                }
                if !matches.aspect.isEmpty {
                    Section(header: SectionTitle("Aspect Ratio Matches")) {
                        ForEach(matches.aspect) { deviceRow($0, shot: shot, showResolution: false) }
                    }
                }
                Section(header: SectionTitle("Generic")) {
                    genericRow("Generic Phone", "iphone", .genericPhone, shot: shot)
                    genericRow("Generic Tablet", "ipad", .genericTablet, shot: shot)
                    genericRow("Browser Window", "macwindow", .browser, shot: shot)
                    genericRow("No Frame", "rectangle", .none, shot: shot)
                }
                Section(header: SectionTitle("All Devices")) {
                    ForEach(DeviceKind.allCases, id: \.self) { kind in
                        DisclosureGroup {
                            ForEach(DeviceCatalog.devices(of: kind)) { deviceRow($0, shot: shot) }
                        } label: {
                            Label(kind.family, systemImage: kind.symbol)
                        }
                    }
                }
            } else {
                Text("Select a screenshot to choose its frame.").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func selectedOptions(shot: Screenshot) -> some View {
        @Bindable var doc = doc
        switch shot.frame {
        case let .device(id, finishName):
            if let spec = DeviceCatalog.spec(id) {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Space.xs) {
                            ForEach(spec.finishes) { finish in
                                Button {
                                    doc.setFrame(.device(id: id, finish: finish.id), for: shot.id)
                                } label: {
                                    VStack(spacing: 2) {
                                        Swatch(color: finish.body.color, selected: finish.id == finishName)
                                        Text(finish.name)
                                            .font(.system(size: 10, weight: finish.id == finishName ? .bold : .medium, design: .rounded))
                                            .foregroundStyle(finish.id == finishName ? Theme.ink : Theme.ink.opacity(0.5))
                                            .lineLimit(1)
                                    }
                                    .frame(minWidth: 56)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(finish.name)
                                .accessibilityAddTraits(finish.id == finishName ? .isSelected : [])
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Finishes")
                }
            }
        case .genericPhone:
            ColorPicker("Frame Color", selection: $doc.style.genericColor.color, supportsOpacity: false)
            Toggle("Dynamic Island", isOn: $doc.style.genericIsland)
            SliderRow(title: "Corner Radius", value: $doc.style.genericCornerRatio, range: 0...0.2)
        case .genericTablet:
            ColorPicker("Frame Color", selection: $doc.style.genericColor.color, supportsOpacity: false)
        case .browser:
            Toggle("Dark Appearance", isOn: $doc.style.browserDark)
            TextField("Address", text: $doc.style.browserURL)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
        case .none:
            Toggle("Rounded Corners", isOn: $doc.style.noFrameRounded)
            if doc.style.noFrameRounded {
                SliderRow(title: "Corner Radius", value: $doc.style.noFrameCornerRatio, range: 0...0.25)
            }
        }
    }

    private func deviceRow(_ spec: DeviceSpec, shot: Screenshot, showResolution: Bool = true) -> some View {
        let selected = shot.frame.deviceID == spec.id
        return Button {
            var finish = spec.finishes[0].id
            if case let .device(_, current) = shot.frame, spec.finishes.contains(where: { $0.id == current }) { finish = current }
            doc.setFrame(.device(id: spec.id, finish: finish), for: shot.id)
        } label: {
            OptionRow(title: spec.name, icon: spec.kind.symbol, selected: selected,
                      detail: showResolution ? spec.screen.label : nil)
        }
    }

    private func genericRow(_ title: String, _ icon: String, _ choice: FrameChoice, shot: Screenshot) -> some View {
        Button { doc.setFrame(choice, for: shot.id) } label: {
            OptionRow(title: title, icon: icon, selected: shot.frame == choice, detail: nil)
        }
    }
}

/// Order and removal for the selected screenshot (the canvas handles drag-to-reorder).
struct ScreenshotActions: View {
    @Environment(ShotMatDocument.self) private var doc
    let shot: Screenshot
    let index: Int

    var body: some View {
        HStack(spacing: Theme.Space.sm) {
            if doc.screenshots.count > 1 {
                chip("arrow.left", "Move Left", enabled: index > 0) { doc.move(shot.id, by: -1) }
                chip("arrow.right", "Move Right", enabled: index < doc.screenshots.count - 1) { doc.move(shot.id, by: 1) }
                Text("\(index + 1) of \(doc.screenshots.count)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.ink.opacity(0.45))
            }
            Spacer()
            Button(role: .destructive) {
                withAnimation(.spring(duration: 0.3)) { doc.remove(shot.id) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: Theme.controlIconWeight))
                    .frame(width: 34, height: 30)
                    .background(Color.red.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Color.red)
            .accessibilityLabel("Remove screenshot")
        }
    }

    private func chip(_ icon: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(duration: 0.3, bounce: 0.2)) { action() }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: Theme.controlIconWeight))
                .frame(width: 34, height: 30)
                .background(Theme.ink.opacity(0.07), in: Capsule())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(enabled ? Theme.ink : Theme.ink.opacity(0.25))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Small, heavy, tracked section label: quieter than stock headers, still clearly structural.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: sectionLabelSize, weight: .heavy, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(Theme.ink.opacity(0.45))
    }

    #if os(macOS)
    private var sectionLabelSize: CGFloat { 10 }
    #else
    private var sectionLabelSize: CGFloat { 11 }
    #endif
}

/// Switches a Duo frame between its postures: closed (cover display), open flat, and half open
/// (Book for landscape shots, Tabletop for portrait). Keeps the chosen finish.
struct DuoPostureToggle: View {
    @Environment(ShotMatDocument.self) private var doc
    let shot: Screenshot

    var body: some View {
        let current = shot.frame.deviceID.flatMap(DuoMode.init(specID:)) ?? .open
        var modes = DuoMode.options(forLandscape: shot.pixelSize.isLandscape)
        // A posture picked from the full device list stays selectable even if it's the "other" half-open one.
        if !modes.contains(current) { modes.append(current) }
        return VStack(alignment: .leading, spacing: Theme.Space.sm) {
            Picker("Duo Posture", selection: Binding(get: { current }, set: { select($0) })) {
                ForEach(modes) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("duoPosture")
            if current == .tent {
                // Which way the tent is turned; the rear leg shows on the opposite side.
                Picker("Tent Angle", selection: Binding(get: { shot.tentFacingLeft },
                                                        set: { doc.setTentFacingLeft($0, for: shot.id) })) {
                    Label("Facing Left", systemImage: "arrow.turn.up.left").tag(true)
                    Label("Facing Right", systemImage: "arrow.turn.up.right").tag(false)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Tent Angle")
                .accessibilityIdentifier("tentAngle")
            }
        }
    }

    private func select(_ mode: DuoMode) {
        var finish = "Space Black"
        if case let .device(_, current) = shot.frame { finish = current }
        doc.setFrame(.device(id: mode.specID, finish: finish), for: shot.id)
    }
}

/// Bold summary of the selected screenshot's frame. Resolution appears only here.
struct FrameHeader: View {
    let shot: Screenshot

    var body: some View {
        let (name, finish) = parts
        HStack(spacing: Theme.Space.md) {
            Image(platformImage: shot.image)
                .resizable().scaledToFit()
                .frame(width: 40, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairline))
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(Theme.display(headerNameSize)).foregroundStyle(Theme.ink).lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text([finish, shot.pixelSize.label].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: headerDetailSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
                    .monospacedDigit()
            }
        }
    }

    private var parts: (String, String?) {
        if case let .device(id, finish) = shot.frame, let spec = DeviceCatalog.spec(id) { return (spec.name, finish) }
        return (shot.frame.title, nil)
    }

    #if os(macOS)
    private var headerNameSize: CGFloat { 15 }
    private var headerDetailSize: CGFloat { 11 }
    #else
    private var headerNameSize: CGFloat { 18 }
    private var headerDetailSize: CGFloat { 12 }
    #endif
}

/// Compact selectable row: selected state is an accent icon + bold title, not just a checkmark.
private struct OptionRow: View {
    let title: String
    let icon: String
    let selected: Bool
    let detail: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: rowIconSize, weight: .semibold))
                .frame(width: 20)
                .foregroundStyle(selected ? Theme.accent : Theme.ink.opacity(0.45))
            Text(title)
                .font(.system(size: rowTitleSize, weight: selected ? .bold : .regular, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 6)
            if let detail {
                Text(detail).font(.caption2.monospacedDigit()).foregroundStyle(Theme.ink.opacity(0.4))
            }
            if selected {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    #if os(macOS)
    private var rowIconSize: CGFloat { 12 }
    private var rowTitleSize: CGFloat { 12.5 }
    #else
    private var rowIconSize: CGFloat { 14 }
    private var rowTitleSize: CGFloat { 15 }
    #endif
}

// MARK: - Background

struct BackgroundInspector: View {
    var compact = false
    @Environment(ShotMatDocument.self) private var doc
    @State private var photoItem: PhotosPickerItem?

    private let solidPresets: [UInt32] = [0xFFFFFF, 0xF2F2F7, 0x1C1C1E, 0x000000, 0x0A84FF, 0x30D158, 0xFF9F0A, 0xFF375F, 0xBF5AF2]

    var body: some View {
        @Bindable var doc = doc
        Form {
            Section {
                let picker = Picker("Background", selection: $doc.style.backgroundType) {
                    ForEach(BackgroundType.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityLabel("Background type")
                .accessibilityValue(doc.style.backgroundType.title)
                if compact {
                    picker.pickerStyle(.menu)
                } else {
                    picker.pickerStyle(.segmented)
                        .labelsHidden()
                        #if os(iOS)
                        .listRowInsets(EdgeInsets(top: Theme.Space.xs, leading: Theme.Space.xs,
                                                  bottom: Theme.Space.xs, trailing: Theme.Space.xs))
                        #endif
                }
            }
            switch doc.style.backgroundType {
            case .none:
                Section { Text("Transparent background. PNG exports keep the transparency.").foregroundStyle(.secondary) }
            case .solid:
                Section {
                    ColorPicker("Color", selection: $doc.style.backgroundColor.color, supportsOpacity: true)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(solidPresets, id: \.self) { hex in
                                let c = RGBAColor(hex: hex)
                                Button {
                                    doc.style.backgroundColor = c
                                    Analytics.shared.capture("preset_applied", ["preset": "solid_\(hex)"])
                                } label: {
                                    Swatch(color: c.color, selected: doc.style.backgroundColor == c)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            case .gradient:
                Section(header: SectionTitle("Presets")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(GradientPreset.all) { p in
                                Button {
                                    doc.style.gradientStart = p.start
                                    doc.style.gradientEnd = p.end
                                    doc.style.gradientAngle = p.angle
                                    Analytics.shared.capture("preset_applied", ["preset": "gradient_\(p.id)"])
                                } label: {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(LinearGradient(colors: [p.start.color, p.end.color], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 44, height: 44)
                                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                Section {
                    Picker("Type", selection: $doc.style.gradientType) {
                        ForEach(GradientType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Gradient type")
                    .accessibilityValue(doc.style.gradientType.title)
                    ColorPicker("Start Color", selection: $doc.style.gradientStart.color)
                    ColorPicker("End Color", selection: $doc.style.gradientEnd.color)
                    if doc.style.gradientType == .linear {
                        SliderRow(title: "Angle", value: $doc.style.gradientAngle, range: 0...360, format: { "\(Int($0))°" })
                    }
                }
            case .photo:
                Section {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(doc.backgroundPhoto == nil ? "Choose Photo" : "Replace Photo", systemImage: "photo")
                    }
                    if doc.backgroundPhoto != nil {
                        Button("Remove Photo", role: .destructive) { doc.backgroundPhoto = nil }
                    }
                }
                Section {
                    SliderRow(title: "Blur", value: $doc.style.photoBlur, range: 0...0.15)
                    SliderRow(title: "Brightness", value: $doc.style.photoBrightness, range: -0.6...0.6)
                    SliderRow(title: "Scale", value: $doc.style.photoScale, range: 1...3, format: { String(format: "%.1f×", $0) })
                }
            case .blurred:
                Section {
                    SliderRow(title: "Blur", value: $doc.style.blurRadius, range: 0...0.15)
                    SliderRow(title: "Brightness", value: $doc.style.blurBrightness, range: -0.6...0.6)
                    SliderRow(title: "Scale", value: $doc.style.blurScale, range: 1...3, format: { String(format: "%.1f×", $0) })
                } footer: {
                    Text("Uses a blurred copy of the first screenshot.")
                }
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                // A full-resolution photo is far more than a backdrop needs; decoding it on every
                // frame was also what made the picker feel sticky.
                if let image = await ImageImporter.load([item]).first {
                    doc.backgroundPhoto = ImageImporter.downscaled(image)
                }
                photoItem = nil
            }
        }
    }
}

// MARK: - Shadow

struct ShadowInspector: View {
    @Environment(ShotMatDocument.self) private var doc

    var body: some View {
        @Bindable var doc = doc
        Form {
            Section {
                Toggle("Shadow", isOn: $doc.style.shadowEnabled)
            }
            if doc.style.shadowEnabled {
                Section {
                    ColorPicker("Color", selection: $doc.style.shadowColor.color, supportsOpacity: true)
                    SliderRow(title: "Radius", value: $doc.style.shadowRadius, range: 0...0.1)
                    SliderRow(title: "Distance", value: $doc.style.shadowDistance, range: 0...0.08)
                    SliderRow(title: "Direction", value: $doc.style.shadowDirection, range: 0...360, format: { "\(Int($0))°" })
                }
            }
        }
    }
}

// MARK: - Layout

struct LayoutInspector: View {
    @Environment(ShotMatDocument.self) private var doc

    var body: some View {
        @Bindable var doc = doc
        Form {
            Section(header: SectionTitle("Padding")) {
                Toggle("Uniform Padding", isOn: $doc.style.uniformPadding)
                if doc.style.uniformPadding {
                    SliderRow(title: "Padding", value: $doc.style.padding, range: 0...0.4)
                } else {
                    SliderRow(title: "Top", value: $doc.style.paddingTop, range: 0...0.4)
                    SliderRow(title: "Bottom", value: $doc.style.paddingBottom, range: 0...0.4)
                    SliderRow(title: "Leading", value: $doc.style.paddingLeading, range: 0...0.4)
                    SliderRow(title: "Trailing", value: $doc.style.paddingTrailing, range: 0...0.4)
                }
            }
            Section(header: SectionTitle("Canvas")) {
                Picker("Aspect Ratio", selection: $doc.style.canvasAspect) {
                    ForEach(CanvasAspect.allCases) { Text($0.title).tag($0) }
                }
                if doc.style.canvasAspect != .automatic {
                    Picker("Scale Mode", selection: $doc.style.scaleMode) {
                        ForEach(ScaleMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Scale mode")
                    .accessibilityValue(doc.style.scaleMode.title)
                }
            }
            if doc.screenshots.count > 1 {
                Section(header: SectionTitle("Multiple Screenshots")) {
                    Picker("Save As", selection: $doc.style.multiOutput) {
                        ForEach(MultiOutput.allCases) { Text($0.title).tag($0) }
                    }
                    SliderRow(title: "Spacing", value: $doc.style.spacing, range: 0...0.3)
                    Toggle("Match Heights", isOn: $doc.style.matchHeights)
                    if !doc.style.matchHeights {
                        Picker("Alignment", selection: $doc.style.alignment) {
                            ForEach(ItemAlignment.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityLabel("Alignment")
                        .accessibilityValue(doc.style.alignment.title)
                    }
                }
            }
        }
    }
}

// MARK: - Export

struct ExportInspector: View {
    @Environment(ShotMatDocument.self) private var doc
    let actions: ExportActions
    @State private var confirmReset = false

    var body: some View {
        @Bindable var doc = doc
        Form {
            Section {
                if doc.style.canvasAspect.pixelSize == nil {
                    Picker("Resolution", selection: $doc.style.exportScale) {
                        Text("1×").tag(1.0)
                        Text("2×").tag(2.0)
                        Text("3×").tag(3.0)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Resolution")
                    .accessibilityValue("\(Int(doc.style.exportScale)) times")
                }
                let size = FrameRenderer.outputSize(shots: separateOrAll, style: doc.style)
                LabeledContent("Output", value: "\(Int(size.width)) × \(Int(size.height)) PNG")
                if doc.screenshots.count > 1 {
                    LabeledContent("Images", value: doc.style.multiOutput == .combined ? "1 combined" : "\(doc.screenshots.count) separate")
                }
            } header: {
                SectionTitle("Resolution")
            } footer: {
                Text("For low resolution screenshots, you may want to artificially increase the resolution for better rendering.")
            }
            Section {
                Button(action: actions.share) { Label("Share…", systemImage: "square.and.arrow.up") }
                Button(action: actions.saveToPhotos) { Label("Save to Photos", systemImage: "photo.badge.arrow.down") }
                Button(action: actions.copy) { Label("Copy to Clipboard", systemImage: "doc.on.doc") }
                #if os(macOS)
                Button(action: actions.saveToFiles) { Label("Export PNG…", systemImage: "square.and.arrow.down") }
                #else
                Button(action: actions.saveToFiles) { Label("Save to Files", systemImage: "folder") }
                #endif
            }
            Section {
                Button("Reset Document Settings", role: .destructive) { confirmReset = true }
            }
        }
        .confirmationDialog("Reset all frame, background, shadow and layout settings?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { doc.resetStyle() }
        }
    }

    private var separateOrAll: [Screenshot] {
        if doc.style.multiOutput == .separate, let first = doc.screenshots.first { return [first] }
        return doc.screenshots
    }
}
