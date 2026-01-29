import SwiftUI
import Combine

/// Central application state managing authentication, subscriptions, vaults, and secrets
@MainActor
final class AppState: ObservableObject {
    // MARK: - Published Properties

    // Authentication
    @Published var isSignedIn = false
    @Published var currentAccount: AzureAccount?
    @Published var isAuthenticating = false
    @Published var selectedDirectory: AzureDirectory = .common
    @Published var customDirectories: [AzureDirectory] = []
    @Published var selectedClientApp: AzureClientApp = .azurePowerShell
    @Published var customClientId: String = ""

    // Subscriptions
    @Published var subscriptions: [Subscription] = []
    @Published var selectedSubscription: Subscription?
    @Published var isLoadingSubscriptions = false
    @Published var availableTenants: [Tenant] = []

    // Key Vaults
    @Published var keyVaults: [KeyVault] = []
    @Published var selectedVault: KeyVault?
    @Published var isLoadingVaults = false

    // Secrets
    @Published var secrets: [SecretProperties] = []
    @Published var selectedSecret: SecretProperties?
    @Published var secretValue: String = ""
    @Published var isLoadingSecrets = false
    @Published var isLoadingSecretValue = false

    // Editor State
    @Published var hasUnsavedChanges = false
    @Published var editorContent = ""

    // UI State
    @Published var showNewSecretSheet = false
    @Published var errorMessage: String?
    @Published var showError = false
    @Published var searchText = ""

    // MARK: - Services

    private let authManager: AuthManager
    private let subscriptionManager: SubscriptionManager
    private let keyVaultManager: KeyVaultManager
    private let secretManager: SecretManager

    // MARK: - Initialization

    init(
        authManager: AuthManager? = nil,
        subscriptionManager: SubscriptionManager? = nil,
        keyVaultManager: KeyVaultManager? = nil,
        secretManager: SecretManager? = nil
    ) {
        self.authManager = authManager ?? AzureAuthManager()
        self.subscriptionManager = subscriptionManager ?? AzureSubscriptionManager()
        self.keyVaultManager = keyVaultManager ?? AzureKeyVaultManager()
        self.secretManager = secretManager ?? AzureSecretManager()

        // Load saved custom directories
        loadCustomDirectories()

        Task {
            await checkExistingAuth()
        }
    }

    // MARK: - Directory Management

    private func loadCustomDirectories() {
        if let data = UserDefaults.standard.data(forKey: "customDirectories"),
           let directories = try? JSONDecoder().decode([AzureDirectory].self, from: data) {
            customDirectories = directories
        }
    }

    private func saveCustomDirectories() {
        if let data = try? JSONEncoder().encode(customDirectories) {
            UserDefaults.standard.set(data, forKey: "customDirectories")
        }
    }

    var allDirectories: [AzureDirectory] {
        [.common, .organizations] + customDirectories
    }

    func addCustomDirectory(tenantId: String, displayName: String) {
        let directory = AzureDirectory(id: tenantId, displayName: displayName)
        if !customDirectories.contains(directory) {
            customDirectories.append(directory)
            saveCustomDirectories()
        }
    }

    func removeCustomDirectory(_ directory: AzureDirectory) {
        customDirectories.removeAll { $0.id == directory.id }
        saveCustomDirectories()
    }

    // MARK: - Authentication

    private func checkExistingAuth() async {
        if let account = await authManager.getCachedAccount() {
            currentAccount = account
            isSignedIn = true
            await loadSubscriptions()
        }
    }

    func signIn() async {
        isAuthenticating = true
        defer { isAuthenticating = false }

        // Configure client app
        if let azureAuthManager = authManager as? AzureAuthManager {
            if !customClientId.isEmpty {
                azureAuthManager.updateCustomClientId(customClientId)
            } else {
                azureAuthManager.updateClientApp(selectedClientApp)
            }
        }

        do {
            let account = try await authManager.signIn(directory: selectedDirectory)
            currentAccount = account
            isSignedIn = true
            await loadSubscriptions()
        } catch AuthError.userCancelled {
            // User cancelled, no error to show
        } catch {
            showError(message: "Sign in failed: \(error.localizedDescription)")
        }
    }

    func signOut() async {
        await authManager.signOut()
        currentAccount = nil
        isSignedIn = false
        subscriptions = []
        selectedSubscription = nil
        keyVaults = []
        selectedVault = nil
        secrets = []
        selectedSecret = nil
        secretValue = ""
        editorContent = ""
        hasUnsavedChanges = false
    }

    // MARK: - Subscriptions

    func loadSubscriptions() async {
        guard isSignedIn else { return }

        isLoadingSubscriptions = true
        defer { isLoadingSubscriptions = false }

        do {
            let token = try await authManager.getAccessToken(for: .management)
            subscriptions = try await subscriptionManager.listSubscriptions(accessToken: token)

            // If no subscriptions found, fetch available tenants to help user
            if subscriptions.isEmpty {
                availableTenants = try await subscriptionManager.listTenants(accessToken: token)
            }

            // Restore last selected subscription
            if let savedId = UserDefaults.standard.string(forKey: "selectedSubscriptionId"),
               let subscription = subscriptions.first(where: { $0.subscriptionId == savedId }) {
                await selectSubscription(subscription)
            } else if let first = subscriptions.first {
                await selectSubscription(first)
            }
        } catch {
            showError(message: "Failed to load subscriptions: \(error.localizedDescription)")
        }
    }

    func selectSubscription(_ subscription: Subscription) async {
        selectedSubscription = subscription
        UserDefaults.standard.set(subscription.subscriptionId, forKey: "selectedSubscriptionId")

        // Clear current selection
        selectedVault = nil
        selectedSecret = nil
        secretValue = ""
        editorContent = ""
        hasUnsavedChanges = false

        await loadKeyVaults()
    }

    // MARK: - Key Vaults

    func loadKeyVaults() async {
        guard let subscription = selectedSubscription else { return }

        isLoadingVaults = true
        defer { isLoadingVaults = false }

        do {
            let token = try await authManager.getAccessToken(for: .management)
            keyVaults = try await keyVaultManager.listKeyVaults(
                subscriptionId: subscription.subscriptionId,
                accessToken: token
            )
        } catch {
            showError(message: "Failed to load Key Vaults: \(error.localizedDescription)")
        }
    }

    func selectVault(_ vault: KeyVault) async {
        selectedVault = vault
        selectedSecret = nil
        secretValue = ""
        editorContent = ""
        hasUnsavedChanges = false

        await loadSecrets()
    }

    func addVaultByUrl(_ urlString: String) async throws {
        guard let url = URL(string: urlString),
              let host = url.host,
              host.hasSuffix(".vault.azure.net") else {
            throw APIError.invalidURL
        }

        // Normalize the URL
        let vaultUri = "https://\(host)"
        let vaultName = host.replacingOccurrences(of: ".vault.azure.net", with: "")

        // Create a minimal KeyVault object
        let vault = KeyVault(
            id: "/manual/\(vaultName)",
            name: vaultName,
            type: "Microsoft.KeyVault/vaults",
            location: "unknown",
            properties: KeyVaultProperties(
                vaultUri: vaultUri,
                tenantId: currentAccount?.tenantId ?? "",
                enableSoftDelete: nil,
                enablePurgeProtection: nil,
                enableRbacAuthorization: nil
            )
        )

        // Add to the list if not already there
        if !keyVaults.contains(where: { $0.name == vaultName }) {
            keyVaults.append(vault)
        }

        // Select it
        await selectVault(vault)
    }

    // MARK: - Secrets

    func loadSecrets() async {
        guard let vault = selectedVault else { return }

        isLoadingSecrets = true
        defer { isLoadingSecrets = false }

        do {
            let token = try await authManager.getAccessToken(for: .keyVault(vault.properties.vaultUri))
            secrets = try await secretManager.listSecrets(vaultUri: vault.properties.vaultUri, accessToken: token)
        } catch {
            showError(message: "Failed to load secrets: \(error.localizedDescription)")
        }
    }

    func selectSecret(_ secret: SecretProperties) async {
        // Check for unsaved changes
        if hasUnsavedChanges {
            // TODO: Show confirmation dialog
        }

        selectedSecret = secret
        await loadSecretValue()
    }

    func loadSecretValue() async {
        guard let vault = selectedVault, let secret = selectedSecret else { return }

        isLoadingSecretValue = true
        defer { isLoadingSecretValue = false }

        do {
            let token = try await authManager.getAccessToken(for: .keyVault(vault.properties.vaultUri))
            let fullSecret = try await secretManager.getSecret(
                name: secret.name,
                vaultUri: vault.properties.vaultUri,
                accessToken: token
            )
            secretValue = fullSecret.value
            editorContent = fullSecret.value
            hasUnsavedChanges = false
        } catch {
            showError(message: "Failed to load secret value: \(error.localizedDescription)")
        }
    }

    func saveSecret() async {
        guard let vault = selectedVault, let secret = selectedSecret else { return }

        do {
            let token = try await authManager.getAccessToken(for: .keyVault(vault.properties.vaultUri))
            _ = try await secretManager.setSecret(
                name: secret.name,
                value: editorContent,
                vaultUri: vault.properties.vaultUri,
                accessToken: token
            )
            secretValue = editorContent
            hasUnsavedChanges = false
        } catch {
            showError(message: "Failed to save secret: \(error.localizedDescription)")
        }
    }

    func createSecret(name: String, value: String) async {
        guard let vault = selectedVault else { return }

        do {
            let token = try await authManager.getAccessToken(for: .keyVault(vault.properties.vaultUri))
            _ = try await secretManager.setSecret(
                name: name,
                value: value,
                vaultUri: vault.properties.vaultUri,
                accessToken: token
            )
            await loadSecrets()
        } catch {
            showError(message: "Failed to create secret: \(error.localizedDescription)")
        }
    }

    func deleteSecret(_ secret: SecretProperties) async {
        guard let vault = selectedVault else { return }

        do {
            let token = try await authManager.getAccessToken(for: .keyVault(vault.properties.vaultUri))
            try await secretManager.deleteSecret(
                name: secret.name,
                vaultUri: vault.properties.vaultUri,
                accessToken: token
            )

            if selectedSecret?.id == secret.id {
                selectedSecret = nil
                secretValue = ""
                editorContent = ""
                hasUnsavedChanges = false
            }

            await loadSecrets()
        } catch {
            showError(message: "Failed to delete secret: \(error.localizedDescription)")
        }
    }

    // MARK: - Refresh

    func refreshCurrentView() async {
        if selectedVault != nil {
            await loadSecrets()
        } else if selectedSubscription != nil {
            await loadKeyVaults()
        } else {
            await loadSubscriptions()
        }
    }

    // MARK: - Editor

    func updateEditorContent(_ content: String) {
        editorContent = content
        hasUnsavedChanges = content != secretValue
    }

    // MARK: - Filtered Data

    var filteredSecrets: [SecretProperties] {
        if searchText.isEmpty {
            return secrets
        }
        return secrets.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    // MARK: - Error Handling

    private func showError(message: String) {
        errorMessage = message
        showError = true
    }
}
