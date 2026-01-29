import Foundation

// MARK: - Protocol

protocol KeyVaultManager: Sendable {
    func listKeyVaults(subscriptionId: String, accessToken: String) async throws -> [KeyVault]
    func getKeyVault(vaultName: String, resourceGroup: String, subscriptionId: String, accessToken: String) async throws -> KeyVault
}

// MARK: - Implementation

final class AzureKeyVaultManager: KeyVaultManager, @unchecked Sendable {
    private static let baseURL = "https://management.azure.com"
    private static let apiVersion = "2023-07-01"

    private let apiClient = APIClient.shared

    func listKeyVaults(subscriptionId: String, accessToken: String) async throws -> [KeyVault] {
        // Use the Key Vault-specific API to list vaults
        // This should require fewer permissions than the generic resource listing
        guard let url = URL(string: "\(Self.baseURL)/subscriptions/\(subscriptionId)/providers/Microsoft.KeyVault/vaults") else {
            throw APIError.invalidURL
        }

        debugLog("Fetching Key Vaults from: \(url.absoluteString)")

        do {
            let vaults: [KeyVault] = try await apiClient.getAllPages(
                initialURL: url,
                accessToken: accessToken,
                apiVersion: Self.apiVersion
            )

            debugLog("Found \(vaults.count) Key Vaults")
            return vaults.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        } catch {
            debugLog("Error listing Key Vaults: \(error)")
            throw error
        }
    }

    func getKeyVault(
        vaultName: String,
        resourceGroup: String,
        subscriptionId: String,
        accessToken: String
    ) async throws -> KeyVault {
        let resourceId = "/subscriptions/\(subscriptionId)/resourceGroups/\(resourceGroup)/providers/Microsoft.KeyVault/vaults/\(vaultName)"
        return try await getKeyVaultDetails(resourceId: resourceId, accessToken: accessToken)
    }

    private func getKeyVaultDetails(resourceId: String, accessToken: String) async throws -> KeyVault {
        guard let url = URL(string: "\(Self.baseURL)\(resourceId)") else {
            throw APIError.invalidURL
        }

        return try await apiClient.get(
            url: url,
            accessToken: accessToken,
            apiVersion: Self.apiVersion
        )
    }
}

// MARK: - Resource Item (for listing)

private struct ResourceItem: Decodable {
    let id: String
    let name: String
    let type: String
    let location: String
}
