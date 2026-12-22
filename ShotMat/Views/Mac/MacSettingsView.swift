#if os(macOS)
import AppKit
import SwiftUI

/// The native Settings window (⌘,). Everything here is Mac-only: the watched screenshot folder,
/// automatic framing and the window appearance override.
struct MacSettingsView: View {
    @AppStorage(ScreenshotLibrary.autoFrameDefaultsKey) private var autoFrame = true
    @AppStorage(ScreenshotLibrary.folderDefaultsKey) private var folderPath = ScreenshotLibrary.defaultFolder.path
    @AppStorage(ScreenshotLibrary.appearanceDefaultsKey) private var appearanceRaw = MacAppearance.system.rawValue

    var body: some View {
        Form {
            Section {
                Toggle("Frame new screenshots automatically", isOn: $autoFrame)
                LabeledContent("Screenshot folder") {
                    HStack(spacing: 8) {
                        Text(displayPath)
                            .font(.system(size: 11).monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 240, alignment: .trailing)
                        Button("Choose…") { chooseFolder() }
                        if folderPath != ScreenshotLibrary.defaultFolder.path {
                            Button("Use Desktop") {
                                folderPath = ScreenshotLibrary.defaultFolder.path
                                UserDefaults.standard.removeObject(forKey: ScreenshotLibrary.bookmarkDefaultsKey)
                            }
                        }
                    }
                }
                Text("ShotMats watches this folder and frames new captures as soon as macOS saves them. Nothing leaves your Mac.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Screenshots")
            }

            Section {
                Picker("Appearance", selection: $appearanceRaw) {
                    ForEach(MacAppearance.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Appearance")
            } footer: {
                Text("“System” follows the Mac’s light or dark appearance.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("ShotMats", value: version)
                LabeledContent("Bundle", value: "com.brainivy.ShotMat")
            } header: {
                Text("About")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding(.vertical, 8)
        .preferredColorScheme(MacAppearance(rawValue: appearanceRaw)?.colorScheme)
    }

    private var displayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if folderPath.hasPrefix(home) {
            return "~" + folderPath.dropFirst(home.count)
        }
        return folderPath
    }

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    private func chooseFolder() {
        guard let url = ScreenshotLibrary.chooseFolder() else { return }
        folderPath = url.path
    }
}
#endif
