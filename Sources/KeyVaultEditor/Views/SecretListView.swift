import SwiftUI

struct SecretListView: View {
    @EnvironmentObject var appState: AppState
    @State private var secretToDelete: SecretProperties?
    @State private var showDeleteConfirmation = false

    var body: some View {
        Group {
            if appState.selectedVault == nil {
                EmptyStateView(
                    icon: "arrow.left.circle",
                    title: "Select a Vault",
                    message: "Choose a Key Vault from the sidebar"
                )
            } else if appState.isLoadingSecrets {
                ProgressView("Loading secrets...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.filteredSecrets.isEmpty {
                if appState.searchText.isEmpty {
                    EmptyStateView(
                        icon: "key",
                        title: "No Secrets",
                        message: "This vault has no secrets yet"
                    )
                } else {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "No Results",
                        message: "No secrets match '\(appState.searchText)'"
                    )
                }
            } else {
                secretList
            }
        }
        .navigationTitle(appState.selectedVault?.name ?? "Secrets")
        .searchable(text: $appState.searchText, prompt: "Search secrets")
        .toolbar {
            if appState.selectedVault != nil {
                ToolbarItem {
                    Button {
                        appState.showNewSecretSheet = true
                    } label: {
                        Label("New Secret", systemImage: "plus")
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete Secret",
            isPresented: $showDeleteConfirmation,
            presenting: secretToDelete
        ) { secret in
            Button("Delete", role: .destructive) {
                Task {
                    await appState.deleteSecret(secret)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { secret in
            Text("Are you sure you want to delete '\(secret.name)'? This action cannot be undone.")
        }
    }

    private var secretList: some View {
        List(appState.filteredSecrets, selection: Binding(
            get: { appState.selectedSecret?.id },
            set: { newValue in
                if let secret = appState.filteredSecrets.first(where: { $0.id == newValue }) {
                    Task {
                        await appState.selectSecret(secret)
                    }
                }
            }
        )) { secret in
            SecretRow(secret: secret)
                .tag(secret.id)
                .contextMenu {
                    Button("Copy Name") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(secret.name, forType: .string)
                    }

                    Divider()

                    Button("Delete", role: .destructive) {
                        secretToDelete = secret
                        showDeleteConfirmation = true
                    }
                }
        }
        .listStyle(.inset)
    }
}

// MARK: - Secret Row

struct SecretRow: View {
    let secret: SecretProperties

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "key.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)

                Text(secret.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                if let contentType = secret.contentType {
                    Label(contentType, systemImage: "doc.text")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let updated = secret.attributes.updatedDate {
                    Text(updated, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
