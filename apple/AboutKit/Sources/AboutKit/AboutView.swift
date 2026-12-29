import SwiftUI

/// An app's icon, version and build, as its Info.plist has them, and its links, for a sheet. Share sends the site.
public struct AboutView: View {
    private let name: String
    private let site: URL
    private let support: String
    private let privacy: URL
    @Environment(\.dismiss) private var dismiss

    /// `support` is an email address.
    public init(name: String, site: URL, support: String, privacy: URL) {
        self.name = name
        self.site = site
        self.support = support
        self.privacy = privacy
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    Link(destination: site) { row("Website", site.host() ?? "") }
                    ShareLink(item: site) { row("Share") }
                    if let mail = URL(string: "mailto:\(support)") { Link(destination: mail) { row("Support", support) } }
                    Link(destination: privacy) { row("Privacy Policy") }
                } header: {
                    VStack(spacing: 4) {
                        if let icon = Self.icon {
                            Image(uiImage: icon).resizable().frame(width: 72, height: 72)
                                .clipShape(.rect(cornerRadius: 16, style: .continuous))
                                .padding(.bottom, 8)
                                .accessibilityHidden(true)
                        }
                        Text(name).font(.title2.bold()).foregroundStyle(Color.primary)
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
        .contentShape(Rectangle())
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "Version \(info["CFBundleShortVersionString"] as? String ?? "") · Build \(info["CFBundleVersion"] as? String ?? "")"
    }

    /// The home screen's icon, square. The build names its files in the Info.plist.
    private static var icon: UIImage? {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        return (primary?["CFBundleIconFiles"] as? [String])?.last.flatMap { UIImage(named: $0) }
    }
}
