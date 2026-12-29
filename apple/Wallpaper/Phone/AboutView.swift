import SwiftUI

/// The app's icon, name and version, and where to read about it, write to us and read the privacy policy, which App Review wants a link to in the app.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Link(destination: URL(string: "https://wallpaper.fyi")!) { row("Website", "wallpaper.fyi") }
                    Link(destination: URL(string: "mailto:support@artifact.com")!) { row("Support", "support@artifact.com") }
                    Link(destination: URL(string: "https://artifact.com/privacy?Artifact+Wallpaper")!) { row("Privacy Policy") }
                } header: {
                    VStack(spacing: 4) {
                        if let icon = Self.icon {
                            Image(uiImage: icon).resizable().frame(width: 72, height: 72)
                                .clipShape(.rect(cornerRadius: 16, style: .continuous))
                                .padding(.bottom, 8)
                                .accessibilityHidden(true)
                        }
                        Text("Artifact Wallpaper").font(.title2.bold()).foregroundStyle(Color.primary)
                        Text(Self.version).font(.subheadline).foregroundStyle(Color.secondary)
                    }
                    .textCase(nil)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 16)
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } }
        }
    }

    private func row(_ title: String, _ value: String = "") -> some View {
        HStack {
            Text(title).foregroundStyle(Color.primary)
            Spacer()
            Text(value).foregroundStyle(Color.secondary)
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "Version \(info["CFBundleShortVersionString"] as? String ?? "") (\(info["CFBundleVersion"] as? String ?? ""))"
    }

    /// The home screen's icon, square. The build names its files in the Info.plist.
    private static var icon: UIImage? {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        return (primary?["CFBundleIconFiles"] as? [String])?.last.flatMap(UIImage.init(named:))
    }
}
