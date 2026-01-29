import Foundation

// MARK: - Protocol

protocol SecretManager: Sendable {
    func listSecrets(vaultUri: String, accessToken: String) async throws -> [SecretProperties]
    func getSecret(name: String, vaultUri: String, accessToken: String) async throws -> Secret
    func setSecret(name: String, value: String, vaultUri: String, accessToken: String) async throws -> Secret
    func deleteSecret(name: String, vaultUri: String, accessToken: String) async throws
    func getSecretVersions(name: String, vaultUri: String, accessToken: String) async throws -> [SecretVersion]
}

// MARK: - Implementation

final class AzureSecretManager: SecretManager, @unchecked Sendable {
    private static let apiVersion = "7.4"

    private let apiClient = APIClient.shared

    func listSecrets(vaultUri: String, accessToken: String) async throws -> [SecretProperties] {
        let baseUri = vaultUri.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseUri)/secrets") else {
            throw APIError.invalidURL
        }

        let secrets: [SecretProperties] = try await apiClient.getAllPages(
            initialURL: url,
            accessToken: accessToken,
            apiVersion: Self.apiVersion
        )

        return secrets
            .filter { $0.attributes.enabled }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func getSecret(name: String, vaultUri: String, accessToken: String) async throws -> Secret {
        let baseUri = vaultUri.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseUri)/secrets/\(name)") else {
            throw APIError.invalidURL
        }

        return try await apiClient.get(
            url: url,
            accessToken: accessToken,
            apiVersion: Self.apiVersion
        )
    }

    func setSecret(name: String, value: String, vaultUri: String, accessToken: String) async throws -> Secret {
        let baseUri = vaultUri.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseUri)/secrets/\(name)") else {
            throw APIError.invalidURL
        }

        let contentType = detectContentType(value)
        let request = SecretSetRequest(value: value, contentType: contentType)

        return try await apiClient.put(
            url: url,
            body: request,
            accessToken: accessToken,
            apiVersion: Self.apiVersion
        )
    }

    func deleteSecret(name: String, vaultUri: String, accessToken: String) async throws {
        let baseUri = vaultUri.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseUri)/secrets/\(name)") else {
            throw APIError.invalidURL
        }

        try await apiClient.delete(
            url: url,
            accessToken: accessToken,
            apiVersion: Self.apiVersion
        )
    }

    func getSecretVersions(name: String, vaultUri: String, accessToken: String) async throws -> [SecretVersion] {
        let baseUri = vaultUri.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseUri)/secrets/\(name)/versions") else {
            throw APIError.invalidURL
        }

        let versions: [SecretVersion] = try await apiClient.getAllPages(
            initialURL: url,
            accessToken: accessToken,
            apiVersion: Self.apiVersion
        )

        return versions.sorted { ($0.attributes.created ?? 0) > ($1.attributes.created ?? 0) }
    }

    // MARK: - Helpers

    private func detectContentType(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)

        // Check if it's JSON
        if (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) ||
           (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) {
            if let data = trimmed.data(using: .utf8),
               let _ = try? JSONSerialization.jsonObject(with: data) {
                return "application/json"
            }
        }

        // Check if it's XML
        if trimmed.hasPrefix("<?xml") || trimmed.hasPrefix("<") && trimmed.hasSuffix(">") {
            return "application/xml"
        }

        return nil
    }
}
