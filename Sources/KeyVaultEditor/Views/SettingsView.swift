import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @AppStorage("autoFormatJSON") private var autoFormatJSON = true
    @AppStorage("clearClipboardTimeout") private var clearClipboardTimeout = 30

    var body: some View {
        TabView {
            generalSettings
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            securitySettings
                .tabItem {
                    Label("Security", systemImage: "lock.shield")
                }
        }
        .frame(width: 450, height: 250)
    }

    private var generalSettings: some View {
        Form {
            Section {
                if let account = appState.currentAccount {
                    LabeledContent("Signed in as") {
                        VStack(alignment: .trailing) {
                            Text(account.displayName)
                            Text(account.email)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button("Sign Out") {
                        Task {
                            await appState.signOut()
                        }
                    }
                } else {
                    Text("Not signed in")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Account")
            }

            Section {
                Toggle("Auto-format JSON on save", isOn: $autoFormatJSON)
            } header: {
                Text("Editor")
            }
        }
        .formStyle(.grouped)
    }

    private var securitySettings: some View {
        Form {
            Section {
                Picker("Clear clipboard after", selection: $clearClipboardTimeout) {
                    Text("Never").tag(0)
                    Text("15 seconds").tag(15)
                    Text("30 seconds").tag(30)
                    Text("1 minute").tag(60)
                    Text("5 minutes").tag(300)
                }
            } header: {
                Text("Clipboard")
            } footer: {
                Text("Automatically clear the clipboard after copying secret values")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
