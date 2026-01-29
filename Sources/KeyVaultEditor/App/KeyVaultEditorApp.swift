import SwiftUI
import AppKit

// MARK: - App Delegate for proper activation

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Activate the app and bring it to foreground
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        // Make sure the main window becomes key
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NSApp.windows.first?.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

// MARK: - Main App

@main
struct KeyVaultEditorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 1000, minHeight: 600)
        }
        .windowStyle(.automatic)
        .commands {
            CommandGroup(replacing: .newItem) { }

            CommandMenu("Secret") {
                Button("New Secret...") {
                    appState.showNewSecretSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command])
                .disabled(appState.selectedVault == nil)

                Button("Save") {
                    NotificationCenter.default.post(name: .saveSecret, object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(!appState.hasUnsavedChanges)

                Divider()

                Button("Refresh") {
                    Task {
                        await appState.refreshCurrentView()
                    }
                }
                .keyboardShortcut("r", modifiers: [.command])
            }

            CommandMenu("Account") {
                if appState.isSignedIn {
                    Button("Sign Out") {
                        Task {
                            await appState.signOut()
                        }
                    }
                } else {
                    Button("Sign In...") {
                        Task {
                            await appState.signIn()
                        }
                    }
                }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}

extension Notification.Name {
    static let saveSecret = Notification.Name("saveSecret")
}
