#if os(macOS)
import PhotosUI
import SwiftUI

/// Mac inspector: a dense, scrollable column built from plain rows instead of `Form`, so wide
/// controls (segmented pickers, sliders, colour wells) always fit the resizable sidebar.
struct MacInspectorPanel: View {
    @Binding var tab: InspectorTab
    let actions: ExportActions
    @Namespace private var pill

    var body: some View {
        VStack(spacing: 0) {
            tabs
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                Group {
                    switch tab {
                    case .frame: MacFrameInspector()
                    case .background: MacBackgroundInspector()
                    case .shadow: MacShadowInspector()
                    case .layout: MacLayoutInspector()
                    case .export: MacExportInspector(actions: actions)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollContentBackground(.hidden)
        }
        .background(Theme.panel)
        .controlSize(.small)
        .font(.system(size: 12))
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
                            .font(.system(size: 12, weight: Theme.controlIconWeight))
                        if selected {
                            Text(t.rawValue)
                                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                                .fixedSize()
                                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                        }
                    }
                    .padding(.horizontal, selected ? 12 : 0)
                    .frame(maxWidth: selected ? nil : .infinity, minHeight: 28)
                    .foregroundStyle(selected ? Color.white : Theme.ink.opacity(0.5))
                    .background {
                        if selected {
                            Capsule().fill(Theme.accent).matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("\(t.rawValue) inspector (⌘\(index + 1))")
                .accessibilityLabel(t.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.ink.opacity(0.06), in: Capsule())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Shared row chrome

private struct MacInspectorSection<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title { SectionTitle(title) }
            content
        }
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MacRow<Trailing: View>: View {
    let label: String
    let trailing: Trailing

    init(_ label: String, @ViewBuilder trailing: () -> Trailing) {
        self.label = label
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.ink.opacity(0.66))
                .lineLimit(1)
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 24)
    }
}

private struct MacToggleRow: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(label).font(.system(size: 11.5)).foregroundStyle(Theme.ink.opacity(0.66))
            Spacer()
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
        .frame(minHeight: 24)
    }
}

private struct MacSlideRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: (Double) -> String = { String(format: "%.0f%%", $0 * 100) }

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).font(.system(size: 11.5)).foregroundStyle(Theme.ink.opacity(0.66))
                Spacer()
                Text(format(value)).font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(Theme.ink.opacity(0.45))
            }
            Slider(value: $value, in: range).controlSize(.mini)
        }
        .padding(.vertical, 2)
    }
}

private struct MacSegmentedRow<Selection: Hashable, Content: View>: View {
    let label: String?
    @Binding var selection: Selection
    let content: Content

    init(_ label: String? = nil, selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        self.label = label
        _selection = selection
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let label {
                Text(label).font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            Picker("", selection: $selection) { content }
                .pickerStyle(.segmented)
                .labelsHidden()
        }
    }
}

private struct MacColorRow: View {
    let label: String
    @Binding var color: Color
    var supportsOpacity = true

    var body: some View {
        MacRow(label) {
            ColorPicker("", selection: $color, supportsOpacity: supportsOpacity)
                .labelsHidden()
        }
    }
}

// MARK: - Frame

private struct MacFrameInspector: View {
    @Environment(ShotMatDocument.self) private var doc

    var body: some View {
        if let index = doc.selectedIndex {
            let shot = doc.screenshots[index]
            let matches = FrameMatcher.matches(for: shot.pixelSize)
            VStack(alignment: .leading, spacing: 0) {
                FrameHeader(shot: shot)
                    .padding(.bottom, 8)
                ScreenshotActions(shot: shot, index: index)
                    .padding(.bottom, 14)

                if let id = shot.frame.deviceID, let spec = DeviceCatalog.spec(id), spec.isDuo {
                    MacInspectorSection("Duo Posture") {
                        DuoPostureToggle(shot: shot)
                        Text("A screenshot can’t tell how the Duo was held. Pick the posture to draw.")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.ink.opacity(0.42))
                    }
                }

                MacInspectorSection(shot.frame.deviceID != nil ? "Color" : "Options") {
                    if shot.frame.deviceID != nil {
                        HStack(alignment: .top, spacing: 8) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                finishPicker(shot: shot)
                            }
                            if doc.screenshots.count > 1 {
                                Button { doc.applyFrameToAll(shot.frame) } label: {
                                    Label("Apply to all", systemImage: "square.on.square")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                .buttonStyle(.plain)
                                .help("Apply this frame to every screenshot")
                                .padding(.top, 4)
                            }
                        }
                    }
                    selectedOptions(shot: shot)
                }

                if !matches.exact.isEmpty {
                    MacInspectorSection("Exact Resolution Matches") {
                        deviceList(matches.exact, shot: shot)
                    }
                }
                if !matches.aspect.isEmpty {
                    MacInspectorSection("Aspect Ratio Matches") {
                        deviceList(matches.aspect, shot: shot)
                    }
                }
                MacInspectorSection("Generic") {
                    genericRow("Generic Phone", "iphone", .genericPhone, shot: shot)
                    genericRow("Generic Tablet", "ipad", .genericTablet, shot: shot)
                    genericRow("Browser Window", "macwindow", .browser, shot: shot)
                    genericRow("No Frame", "rectangle", .none, shot: shot)
                }
                MacInspectorSection("All Devices") {
                    ForEach(DeviceKind.allCases, id: \.self) { kind in
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 1) {
                                ForEach(DeviceCatalog.devices(of: kind)) { spec in
                                    deviceRow(spec, shot: shot, showResolution: true)
                                }
                            }
                            .padding(.top, 3)
                        } label: {
                            Label(kind.family, systemImage: kind.symbol)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Theme.ink.opacity(0.75))
                        }
                        .tint(Theme.accent)
                    }
                }
            }
        } else {
            Text("Select a screenshot to choose its frame.")
                .foregroundStyle(Theme.ink.opacity(0.5))
        }
    }

    private func finishPicker(shot: Screenshot) -> some View {
        let finishName: String = {
            if case let .device(_, name) = shot.frame { return name }
            return ""
        }()
        let spec = shot.frame.deviceID.flatMap(DeviceCatalog.spec)
        return HStack(spacing: 5) {
            ForEach(spec?.finishes ?? []) { finish in
                Button {
                    if let id = shot.frame.deviceID {
                        doc.setFrame(.device(id: id, finish: finish.id), for: shot.id)
                    }
                } label: {
                    VStack(spacing: 3) {
                        Swatch(color: finish.body.color, selected: finish.id == finishName, size: 22)
                        Text(finish.name)
                            .font(.system(size: 9, weight: finish.id == finishName ? .bold : .regular, design: .rounded))
                            .foregroundStyle(Theme.ink.opacity(finish.id == finishName ? 0.9 : 0.45))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(width: 64)
                }
                .buttonStyle(.plain)
                .help(finish.name)
                .accessibilityLabel(finish.name)
                .accessibilityAddTraits(finish.id == finishName ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func selectedOptions(shot: Screenshot) -> some View {
        @Bindable var doc = doc
        switch shot.frame {
        case .device:
            EmptyView()
        case .genericPhone:
            VStack(alignment: .leading, spacing: 8) {
                MacColorRow(label: "Frame Color", color: $doc.style.genericColor.color, supportsOpacity: false)
                MacToggleRow(label: "Dynamic Island", isOn: $doc.style.genericIsland)
                MacSlideRow(title: "Corner Radius", value: $doc.style.genericCornerRatio, range: 0...0.2)
            }
        case .genericTablet:
            MacColorRow(label: "Frame Color", color: $doc.style.genericColor.color, supportsOpacity: false)
        case .browser:
            VStack(alignment: .leading, spacing: 8) {
                MacToggleRow(label: "Dark Appearance", isOn: $doc.style.browserDark)
                TextField("Address", text: $doc.style.browserURL)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .autocorrectionDisabled()
            }
        case .none:
            VStack(alignment: .leading, spacing: 8) {
                MacToggleRow(label: "Rounded Corners", isOn: $doc.style.noFrameRounded)
                if doc.style.noFrameRounded {
                    MacSlideRow(title: "Corner Radius", value: $doc.style.noFrameCornerRatio, range: 0...0.25)
                }
            }
        }
    }

    private func deviceList(_ specs: [DeviceSpec], shot: Screenshot) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(specs) { spec in
                deviceRow(spec, shot: shot, showResolution: false)
            }
        }
    }

    private func deviceRow(_ spec: DeviceSpec, shot: Screenshot, showResolution: Bool) -> some View {
        MacDeviceRow(spec: spec, shot: shot, showResolution: showResolution) { choice in
            doc.setFrame(choice, for: shot.id)
        }
    }

    private func genericRow(_ title: String, _ icon: String, _ choice: FrameChoice, shot: Screenshot) -> some View {
        MacGenericRow(title: title, icon: icon, selected: shot.frame == choice) {
            doc.setFrame(choice, for: shot.id)
        }
    }
}

private struct MacDeviceRow: View {
    let spec: DeviceSpec
    let shot: Screenshot
    let showResolution: Bool
    let select: (FrameChoice) -> Void
    @State private var hovered = false

    var body: some View {
        let selected = shot.frame.deviceID == spec.id
        Button {
            var finish = spec.finishes[0].id
            if case let .device(_, current) = shot.frame, spec.finishes.contains(where: { $0.id == current }) {
                finish = current
            }
            select(.device(id: spec.id, finish: finish))
        } label: {
            HStack(spacing: 8) {
                Image(systemName: spec.kind.symbol)
                    .font(.system(size: 11))
                    .frame(width: 16)
                    .foregroundStyle(selected ? Theme.accent : Theme.ink.opacity(0.4))
                Text(spec.name)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if showResolution {
                    Text(spec.screen.label)
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundStyle(Theme.ink.opacity(0.35))
                }
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 26)
            .background(selected ? Theme.accent.opacity(0.10) : (hovered ? Theme.ink.opacity(0.05) : .clear),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct MacGenericRow: View {
    let title: String
    let icon: String
    let selected: Bool
    let select: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .frame(width: 16)
                    .foregroundStyle(selected ? Theme.accent : Theme.ink.opacity(0.4))
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 26)
            .background(selected ? Theme.accent.opacity(0.10) : (hovered ? Theme.ink.opacity(0.05) : .clear),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Background

private struct MacBackgroundInspector: View {
    @Environment(ShotMatDocument.self) private var doc
    @State private var photoItem: PhotosPickerItem?

    private let solidPresets: [UInt32] = [0xFFFFFF, 0xF2F2F7, 0x1C1C1E, 0x000000, 0x0A84FF, 0x30D158, 0xFF9F0A, 0xFF375F, 0xBF5AF2]

    var body: some View {
        @Bindable var doc = doc
        VStack(alignment: .leading, spacing: 0) {
            MacInspectorSection("Background") {
                MacSegmentedRow(selection: $doc.style.backgroundType) {
                    ForEach(BackgroundType.allCases) { Text($0.title).tag($0) }
                }
            }

            switch doc.style.backgroundType {
            case .none:
                MacInspectorSection {
                    Text("Transparent background. PNG exports keep the transparency.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.ink.opacity(0.45))
                }
            case .solid:
                MacInspectorSection("Color") {
                    MacColorRow(label: "Fill", color: $doc.style.backgroundColor.color)
                    presetSwatches
                }
            case .gradient:
                MacInspectorSection("Presets") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(GradientPreset.all) { preset in                                Button {
                                    doc.style.gradientStart = preset.start
                                    doc.style.gradientEnd = preset.end
                                    doc.style.gradientAngle = preset.angle
                                } label: {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(LinearGradient(colors: [preset.start.color, preset.end.color],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 36, height: 36)
                                        .overlay(RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(Theme.ink.opacity(0.10)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }
                MacInspectorSection("Gradient") {
                    MacSegmentedRow(selection: $doc.style.gradientType) {
                        ForEach(GradientType.allCases) { Text($0.title).tag($0) }
                    }
                    MacColorRow(label: "Start", color: $doc.style.gradientStart.color)
                    MacColorRow(label: "End", color: $doc.style.gradientEnd.color)
                    if doc.style.gradientType == .linear {
                        MacSlideRow(title: "Angle", value: $doc.style.gradientAngle, range: 0...360,
                                    format: { "\(Int($0))°" })
                    }
                }
            case .photo:
                MacInspectorSection("Photo") {
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(doc.backgroundPhoto == nil ? "Choose Photo" : "Replace Photo",
                                  systemImage: "photo")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        if doc.backgroundPhoto != nil {
                            Button("Remove") { doc.backgroundPhoto = nil }
                                .buttonStyle(.bordered)
                                .tint(.red)
                        }
                    }
                    MacSlideRow(title: "Blur", value: $doc.style.photoBlur, range: 0...0.15)
                    MacSlideRow(title: "Brightness", value: $doc.style.photoBrightness, range: -0.6...0.6)
                    MacSlideRow(title: "Scale", value: $doc.style.photoScale, range: 1...3,
                                format: { String(format: "%.1f×", $0) })
                }
            case .blurred:
                MacInspectorSection("Blurred Backdrop") {
                    MacSlideRow(title: "Blur", value: $doc.style.blurRadius, range: 0...0.15)
                    MacSlideRow(title: "Brightness", value: $doc.style.blurBrightness, range: -0.6...0.6)
                    MacSlideRow(title: "Scale", value: $doc.style.blurScale, range: 1...3,
                                format: { String(format: "%.1f×", $0) })
                    Text("Uses a blurred copy of the first screenshot.")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.ink.opacity(0.42))
                }
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let image = await ImageImporter.load([item]).first {
                    doc.backgroundPhoto = ImageImporter.downscaled(image)
                }
                photoItem = nil
            }
        }
    }

    private var presetSwatches: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                ForEach(solidPresets, id: \.self) { hex in
                    let color = RGBAColor(hex: hex)
                    Button { doc.style.backgroundColor = color } label: {
                        Swatch(color: color.color, selected: doc.style.backgroundColor == color, size: 22)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Shadow

private struct MacShadowInspector: View {
    @Environment(ShotMatDocument.self) private var doc

    var body: some View {
        @Bindable var doc = doc
        VStack(alignment: .leading, spacing: 0) {
            MacInspectorSection("Shadow") {
                MacToggleRow(label: "Shadow", isOn: $doc.style.shadowEnabled)
                if doc.style.shadowEnabled {
                    MacColorRow(label: "Color", color: $doc.style.shadowColor.color)
                    MacSlideRow(title: "Radius", value: $doc.style.shadowRadius, range: 0...0.1)
                    MacSlideRow(title: "Distance", value: $doc.style.shadowDistance, range: 0...0.08)
                    MacSlideRow(title: "Direction", value: $doc.style.shadowDirection, range: 0...360,
                                format: { "\(Int($0))°" })
                }
            }
        }
    }
}

// MARK: - Layout

private struct MacLayoutInspector: View {
    @Environment(ShotMatDocument.self) private var doc

    var body: some View {
        @Bindable var doc = doc
        VStack(alignment: .leading, spacing: 0) {
            MacInspectorSection("Padding") {
                MacToggleRow(label: "Uniform Padding", isOn: $doc.style.uniformPadding)
                if doc.style.uniformPadding {
                    MacSlideRow(title: "Padding", value: $doc.style.padding, range: 0...0.4)
                } else {
                    MacSlideRow(title: "Top", value: $doc.style.paddingTop, range: 0...0.4)
                    MacSlideRow(title: "Bottom", value: $doc.style.paddingBottom, range: 0...0.4)
                    MacSlideRow(title: "Leading", value: $doc.style.paddingLeading, range: 0...0.4)
                    MacSlideRow(title: "Trailing", value: $doc.style.paddingTrailing, range: 0...0.4)
                }
            }

            MacInspectorSection("Canvas") {
                MacRow("Aspect Ratio") {
                    Picker("", selection: $doc.style.canvasAspect) {
                        ForEach(CanvasAspect.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                }
                if doc.style.canvasAspect != .automatic {
                    MacSegmentedRow("Scale Mode", selection: $doc.style.scaleMode) {
                        ForEach(ScaleMode.allCases) { Text($0.title).tag($0) }
                    }
                }
            }

            if doc.screenshots.count > 1 {
                MacInspectorSection("Multiple Screenshots") {
                    MacRow("Save As") {
                        Picker("", selection: $doc.style.multiOutput) {
                            ForEach(MultiOutput.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    MacSlideRow(title: "Spacing", value: $doc.style.spacing, range: 0...0.3)
                    MacToggleRow(label: "Match Heights", isOn: $doc.style.matchHeights)
                    if !doc.style.matchHeights {
                        MacSegmentedRow("Alignment", selection: $doc.style.alignment) {
                            ForEach(ItemAlignment.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Export

private struct MacExportInspector: View {
    @Environment(ShotMatDocument.self) private var doc
    let actions: ExportActions
    @State private var confirmReset = false

    var body: some View {
        @Bindable var doc = doc
        VStack(alignment: .leading, spacing: 0) {
            MacInspectorSection("Resolution") {
                if doc.style.canvasAspect.pixelSize == nil {
                    MacSegmentedRow(selection: $doc.style.exportScale) {
                        Text("1×").tag(1.0)
                        Text("2×").tag(2.0)
                        Text("3×").tag(3.0)
                    }
                    .accessibilityLabel("Resolution")
                }
                let size = FrameRenderer.outputSize(shots: outputShots, style: doc.style)
                MacRow("Output") {
                    Text("\(Int(size.width)) × \(Int(size.height)) PNG")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(Theme.ink.opacity(0.5))
                }
                if doc.screenshots.count > 1 {
                    MacRow("Images") {
                        Text(doc.style.multiOutput == .combined ? "1 combined" : "\(doc.screenshots.count) separate")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.ink.opacity(0.5))
                    }
                }
                Text("For low resolution screenshots, raise the resolution for a sharper export.")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.ink.opacity(0.42))
            }

            MacInspectorSection("Export") {
                VStack(spacing: 6) {
                    ExportActionButton(title: "Export PNG…", icon: "square.and.arrow.down", action: actions.saveToFiles)
                    ExportActionButton(title: "Share…", icon: "square.and.arrow.up", action: actions.share)
                    ExportActionButton(title: "Copy to Clipboard", icon: "doc.on.doc", action: actions.copy)
                    ExportActionButton(title: "Save to Photos", icon: "photo.badge.arrow.down", action: actions.saveToPhotos)
                }
            }

            MacInspectorSection {
                Button("Reset Document Settings", role: .destructive) { confirmReset = true }
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .buttonStyle(.plain)
            }
        }
        .alert("Reset all frame, background, shadow and layout settings?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { doc.resetStyle() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var outputShots: [Screenshot] {
        if doc.style.multiOutput == .separate, let first = doc.screenshots.first { return [first] }
        return doc.screenshots
    }
}

private struct ExportActionButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 11)).frame(width: 16)
                Text(title).font(.system(size: 11.5, weight: .medium))
                Spacer()
            }
            .foregroundStyle(Theme.ink.opacity(hovered ? 0.95 : 0.8))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(hovered ? Theme.ink.opacity(0.07) : Theme.raised,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
#endif
