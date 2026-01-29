import Foundation

// MARK: - Account

struct AzureAccount: Identifiable, Codable, Equatable {
    let id: String
    let displayName: String
    let email: String
    let tenantId: String

    var initials: String {
        let components = displayName.split(separator: " ")
        if components.count >= 2 {
            return String(components[0].prefix(1) + components[1].prefix(1)).uppercased()
        }
        return String(displayName.prefix(2)).uppercased()
    }
}

// MARK: - Subscription

struct SubscriptionListResponse: Codable {
    let value: [Subscription]
    let nextLink: String?
}

struct Subscription: Identifiable, Codable, Equatable {
    let id: String
    let subscriptionId: String
    let displayName: String
    let state: String
    let tenantId: String?

    enum CodingKeys: String, CodingKey {
        case id
        case subscriptionId
        case displayName
        case state
        case tenantId
    }
}

// MARK: - Key Vault

struct KeyVaultListResponse: Codable {
    let value: [KeyVault]
    let nextLink: String?
}

struct KeyVault: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let type: String
    let location: String
    let properties: KeyVaultProperties

    var resourceGroup: String {
        // Extract resource group from id: /subscriptions/.../resourceGroups/NAME/...
        let components = id.split(separator: "/")
        if let index = components.firstIndex(of: "resourceGroups"),
           index + 1 < components.count {
            return String(components[index + 1])
        }
        return ""
    }
}

struct KeyVaultProperties: Codable, Equatable {
    let vaultUri: String
    let tenantId: String
    let enableSoftDelete: Bool?
    let enablePurgeProtection: Bool?
    let enableRbacAuthorization: Bool?
}

// MARK: - Secret

struct SecretListResponse: Codable {
    let value: [SecretProperties]
    let nextLink: String?
}

struct SecretProperties: Identifiable, Codable, Equatable {
    let id: String
    let attributes: SecretAttributes
    let contentType: String?

    var name: String {
        // Extract name from id: https://vault.vault.azure.net/secrets/NAME
        guard let url = URL(string: id) else { return id }
        return url.lastPathComponent
    }

    var vaultUri: String {
        // Extract vault URI from id
        guard let url = URL(string: id),
              let scheme = url.scheme,
              let host = url.host else { return "" }
        return "\(scheme)://\(host)"
    }
}

struct SecretAttributes: Codable, Equatable {
    let enabled: Bool
    let created: Int?
    let updated: Int?
    let expires: Int?
    let notBefore: Int?

    var createdDate: Date? {
        created.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    var updatedDate: Date? {
        updated.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    var expiresDate: Date? {
        expires.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }
}

struct Secret: Codable {
    let value: String
    let id: String
    let attributes: SecretAttributes
    let contentType: String?

    var name: String {
        guard let url = URL(string: id) else { return id }
        return url.pathComponents.dropFirst(2).first ?? id
    }
}

struct SecretSetRequest: Codable {
    let value: String
    let contentType: String?
    let attributes: SecretSetAttributes?

    init(value: String, contentType: String? = nil) {
        self.value = value
        self.contentType = contentType
        self.attributes = SecretSetAttributes(enabled: true)
    }
}

struct SecretSetAttributes: Codable {
    let enabled: Bool
}

// MARK: - Secret Version

struct SecretVersionListResponse: Codable {
    let value: [SecretVersion]
    let nextLink: String?
}

struct SecretVersion: Identifiable, Codable, Equatable {
    let id: String
    let attributes: SecretAttributes

    var version: String {
        guard let url = URL(string: id) else { return id }
        return url.lastPathComponent
    }
}

// MARK: - API Errors

struct AzureErrorResponse: Codable {
    let error: AzureError
}

struct AzureError: Codable {
    let code: String
    let message: String
}
