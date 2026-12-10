import SwiftUI

/// External links shown in the app, kept in one place so other screens can reuse them.
enum AppLinks {
    static let privacy = URL(string: "https://gabrielfjrfi.github.io/Reconciler-for-YNAB/privacy")!
    static let support = URL(string: "https://github.com/gabrielfjrfi/Reconciler-for-YNAB/issues")!
}

struct AboutView: View {
    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    var body: some View {
        Form {
            Group {
                Section {
                    LabeledContent("App", value: "Reconciler for YNAB")
                    LabeledContent("Version", value: versionText)
                }

                Section {
                    Link("Privacy policy", destination: AppLinks.privacy)
                    Link("Support", destination: AppLinks.support)
                }

                Section {
                    Text("Reconciler is an independent app. It is not affiliated with, sponsored by or endorsed by YNAB (You Need A Budget) or Up. YNAB and Up are trademarks of their respective owners.")
                    Text("Your tokens and transactions stay on this iPhone. The app talks only to the YNAB and Up APIs, and the developer never receives your data.")
                }
            }
            .appCardRows()
        }
        .appListSurface()
        .navigationTitle("About Reconciler")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
#Preview("About") {
    NavigationStack {
        AboutView()
    }
}
#endif
