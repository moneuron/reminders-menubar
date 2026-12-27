import SwiftUI

struct AboutSettingsTab: View {
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .frame(width: 140, height: 140)
                .padding(24)

            VStack(alignment: .leading, spacing: 0) {
                Text(AppConstants.appName)
                    .font(.system(size: 28))

                Text("Version \(AppConstants.displayVersion)")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .padding(.top, 12)

                Text("\(AppConstants.appName) is an open source software licensed under the terms of the \("GNU General Public License v3.0").")
                .font(.system(size: 11))
                .padding(.trailing, 24)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 28)

                HStack {
                    Button(action: {
                        if let url = URL(string: GithubConstants.repositoryPage) {
                            NSWorkspace.shared.open(url)
                        }
                    }) {
                        Text("See more on GitHub")
                    }
                }
                .padding(.top, 16)
            }
            .padding(.top, 32)
            .padding(.bottom, 20)
            .padding(.trailing, 24)
        }
        .padding(.horizontal, 12)
    }
}

#Preview {
    AboutSettingsTab()
}
