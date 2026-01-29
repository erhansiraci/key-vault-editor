import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if appState.isSignedIn {
                MainView()
            } else {
                SignInView()
            }
        }
        .alert("Error", isPresented: $appState.showError) {
            Button("OK") {
                appState.errorMessage = nil
            }
        } message: {
            Text(appState.errorMessage ?? "An unknown error occurred")
        }
        .sheet(isPresented: $appState.showNewSecretSheet) {
            NewSecretSheet()
        }
    }
}

// MARK: - Sign In View

struct SignInView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAddDirectory = false
    @State private var showAdvanced = false
    @State private var newTenantId = ""
    @State private var newTenantName = ""

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "key.viewfinder")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                Text("Key Vault Editor")
                    .font(.largeTitle)
                    .fontWeight(.semibold)

                Text("Sign in with your Azure account to manage Key Vault secrets")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            // Directory picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Azure Directory")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Picker("Directory", selection: $appState.selectedDirectory) {
                        ForEach(appState.allDirectories) { directory in
                            Text(directory.displayName).tag(directory)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 280)

                    Button {
                        showAddDirectory = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("Add custom directory")
                }
            }

            // Advanced options
            DisclosureGroup("Advanced Options", isExpanded: $showAdvanced) {
                VStack(alignment: .leading, spacing: 12) {
                    // Client app picker
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Client Application")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Picker("Client App", selection: $appState.selectedClientApp) {
                            ForEach(AzureClientApp.allCases) { app in
                                Text(app.displayName).tag(app)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 280)
                    }

                    // Custom client ID
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom Client ID (optional)")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextField("Enter your app registration client ID", text: $appState.customClientId)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 280)
                    }

                    Text("If your organization restricts app access, you may need to register your own app or use a different client.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .frame(width: 280)
                }
                .padding(.top, 8)
            }
            .frame(width: 300)

            Button {
                Task {
                    await appState.signIn()
                }
            } label: {
                HStack {
                    if appState.isAuthenticating {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "person.badge.key")
                    }
                    Text("Sign In with Azure")
                }
                .frame(minWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(appState.isAuthenticating)
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showAddDirectory) {
            AddDirectorySheet(
                tenantId: $newTenantId,
                tenantName: $newTenantName,
                onAdd: {
                    appState.addCustomDirectory(tenantId: newTenantId, displayName: newTenantName)
                    newTenantId = ""
                    newTenantName = ""
                    showAddDirectory = false
                },
                onCancel: {
                    newTenantId = ""
                    newTenantName = ""
                    showAddDirectory = false
                }
            )
        }
    }
}

// MARK: - Add Directory Sheet

struct AddDirectorySheet: View {
    @Binding var tenantId: String
    @Binding var tenantName: String
    let onAdd: () -> Void
    let onCancel: () -> Void

    var isValid: Bool {
        !tenantId.isEmpty && !tenantName.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Add Azure Directory")
                    .font(.headline)
                Spacer()
                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            // Tenant ID field
            VStack(alignment: .leading, spacing: 6) {
                Text("Tenant ID or Domain")
                    .font(.subheadline)
                    .fontWeight(.medium)

                TextField("", text: $tenantId, prompt: Text("Enter tenant ID or domain"))
                    .textFieldStyle(.roundedBorder)

                Text("e.g., contoso.onmicrosoft.com or 12345678-1234-1234-1234-123456789012")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Display Name field
            VStack(alignment: .leading, spacing: 6) {
                Text("Display Name")
                    .font(.subheadline)
                    .fontWeight(.medium)

                TextField("", text: $tenantName, prompt: Text("Enter a friendly name"))
                    .textFieldStyle(.roundedBorder)

                Text("A friendly name for this directory")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Divider()

            // Buttons
            HStack {
                Button("Cancel") {
                    onCancel()
                }
                .keyboardShortcut(.escape)

                Spacer()

                Button("Add") {
                    onAdd()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValid)
                .keyboardShortcut(.return)
            }
        }
        .padding(20)
        .frame(width: 420, height: 300)
    }
}

// MARK: - Main View

struct MainView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if appState.subscriptions.isEmpty && !appState.isLoadingSubscriptions {
                NoSubscriptionsView()
            } else {
                NavigationSplitView {
                    SidebarView()
                        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 300)
                } content: {
                    SecretListView()
                        .navigationSplitViewColumnWidth(min: 200, ideal: 280, max: 400)
                } detail: {
                    EditorView()
                }
                .toolbar {
                    ToolbarItemGroup(placement: .navigation) {
                        SubscriptionPicker()
                    }

                    ToolbarItemGroup(placement: .primaryAction) {
                        if appState.hasUnsavedChanges {
                            Button {
                                Task {
                                    await appState.saveSecret()
                                }
                            } label: {
                                Label("Save", systemImage: "square.and.arrow.down")
                            }
                            .help("Save (Cmd+S)")
                        }

                        Button {
                            Task {
                                await appState.refreshCurrentView()
                            }
                        } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                        .help("Refresh (Cmd+R)")

                        AccountMenu()
                    }
                }
            }
        }
    }
}

// MARK: - No Subscriptions View

struct NoSubscriptionsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)

            VStack(spacing: 8) {
                Text("No Subscriptions Found")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("Your account doesn't have access to any Azure subscriptions in the current directory.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
            }

            if !appState.availableTenants.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Available Directories:")
                        .font(.headline)

                    Text("Sign in to a specific directory where you have subscriptions:")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(appState.availableTenants) { tenant in
                                TenantRow(tenant: tenant)
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                }
                .frame(width: 400)
                .padding()
                .background(Color(nsColor: .windowBackgroundColor))
                .cornerRadius(8)
            }

            HStack(spacing: 16) {
                Button("Sign Out") {
                    Task {
                        await appState.signOut()
                    }
                }

                Button {
                    Task {
                        await appState.loadSubscriptions()
                    }
                } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                AccountMenu()
            }
        }
    }
}

// MARK: - Tenant Row

struct TenantRow: View {
    @EnvironmentObject var appState: AppState
    let tenant: Tenant

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(tenant.displayName ?? "Unknown Directory")
                    .fontWeight(.medium)

                Text(tenant.defaultDomain ?? tenant.tenantId)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Sign In") {
                // Add as custom directory and sign in
                let name = tenant.displayName ?? tenant.defaultDomain ?? tenant.tenantId
                appState.addCustomDirectory(tenantId: tenant.tenantId, displayName: name)
                appState.selectedDirectory = AzureDirectory(id: tenant.tenantId, displayName: name)
                Task {
                    await appState.signOut()
                    await appState.signIn()
                }
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.background)
        .cornerRadius(6)
    }
}

// MARK: - Subscription Picker

struct SubscriptionPicker: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Menu {
            ForEach(appState.subscriptions) { subscription in
                Button {
                    Task {
                        await appState.selectSubscription(subscription)
                    }
                } label: {
                    HStack {
                        Text(subscription.displayName)
                        if subscription.id == appState.selectedSubscription?.id {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            if appState.subscriptions.isEmpty {
                Text("No subscriptions available")
                    .foregroundStyle(.secondary)
            }
        } label: {
            HStack {
                Image(systemName: "rectangle.stack")
                Text(appState.selectedSubscription?.displayName ?? "Select Subscription")
                    .lineLimit(1)
            }
        }
        .disabled(appState.isLoadingSubscriptions)
    }
}

// MARK: - Account Menu

struct AccountMenu: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Menu {
            if let account = appState.currentAccount {
                Section {
                    Text(account.displayName)
                    Text(account.email)
                        .foregroundStyle(.secondary)
                }

                Divider()

                Button("Sign Out") {
                    Task {
                        await appState.signOut()
                    }
                }
            }
        } label: {
            Label("Account", systemImage: "person.circle")
        }
    }
}
