import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAddVaultSheet = false

    var body: some View {
        Group {
            if appState.isLoadingVaults {
                ProgressView("Loading vaults...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.keyVaults.isEmpty {
                VStack(spacing: 16) {
                    EmptyStateView(
                        icon: "lock.rectangle.stack",
                        title: "No Key Vaults",
                        message: "No Key Vaults found or insufficient permissions"
                    )

                    Button {
                        showAddVaultSheet = true
                    } label: {
                        Label("Add Vault Manually", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                vaultList
            }
        }
        .navigationTitle("Key Vaults")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddVaultSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .help("Add Key Vault by URL")
            }
        }
        .sheet(isPresented: $showAddVaultSheet) {
            AddVaultSheet(isPresented: $showAddVaultSheet)
        }
    }

    private var vaultList: some View {
        List(appState.keyVaults, selection: Binding(
            get: { appState.selectedVault?.id },
            set: { newValue in
                if let vault = appState.keyVaults.first(where: { $0.id == newValue }) {
                    Task {
                        await appState.selectVault(vault)
                    }
                }
            }
        )) { vault in
            VaultRow(vault: vault)
                .tag(vault.id)
        }
        .listStyle(.sidebar)
    }
}

// MARK: - Vault Row

struct VaultRow: View {
    let vault: KeyVault

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: "lock.rectangle")
                    .foregroundStyle(.blue)
                Text(vault.name)
                    .fontWeight(.medium)
            }

            Text(vault.resourceGroup)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Empty State

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(.secondary)

            Text(title)
                .font(.headline)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Add Vault Sheet

struct AddVaultSheet: View {
    @EnvironmentObject var appState: AppState
    @Binding var isPresented: Bool
    @State private var vaultUrl = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    var isValidUrl: Bool {
        guard let url = URL(string: vaultUrl),
              let host = url.host else { return false }
        return host.hasSuffix(".vault.azure.net")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Add Key Vault")
                    .font(.headline)
                Spacer()
                Button {
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Key Vault URL")
                    .font(.subheadline)
                    .fontWeight(.medium)

                TextField("", text: $vaultUrl, prompt: Text("https://your-vault.vault.azure.net"))
                    .textFieldStyle(.roundedBorder)

                Text("Enter the full URL of your Key Vault")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            Divider()

            HStack {
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.escape)

                Spacer()

                Button {
                    Task {
                        await addVault()
                    }
                } label: {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Add")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValidUrl || isLoading)
                .keyboardShortcut(.return)
            }
        }
        .padding(20)
        .frame(width: 400, height: 250)
    }

    private func addVault() async {
        isLoading = true
        errorMessage = nil

        do {
            try await appState.addVaultByUrl(vaultUrl)
            isPresented = false
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}
