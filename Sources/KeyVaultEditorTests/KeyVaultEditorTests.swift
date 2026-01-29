import XCTest
@testable import KeyVaultEditor

final class KeyVaultEditorTests: XCTestCase {

    func testSubscriptionParsing() throws {
        let json = """
        {
            "id": "/subscriptions/12345-abcde",
            "subscriptionId": "12345-abcde",
            "displayName": "Test Subscription",
            "state": "Enabled",
            "tenantId": "tenant-123"
        }
        """

        let data = json.data(using: .utf8)!
        let subscription = try JSONDecoder().decode(Subscription.self, from: data)

        XCTAssertEqual(subscription.subscriptionId, "12345-abcde")
        XCTAssertEqual(subscription.displayName, "Test Subscription")
        XCTAssertEqual(subscription.state, "Enabled")
    }

    func testKeyVaultParsing() throws {
        let json = """
        {
            "id": "/subscriptions/sub-123/resourceGroups/rg-test/providers/Microsoft.KeyVault/vaults/my-vault",
            "name": "my-vault",
            "type": "Microsoft.KeyVault/vaults",
            "location": "eastus",
            "properties": {
                "vaultUri": "https://my-vault.vault.azure.net/",
                "tenantId": "tenant-123",
                "enableSoftDelete": true,
                "enablePurgeProtection": true,
                "enableRbacAuthorization": true
            }
        }
        """

        let data = json.data(using: .utf8)!
        let vault = try JSONDecoder().decode(KeyVault.self, from: data)

        XCTAssertEqual(vault.name, "my-vault")
        XCTAssertEqual(vault.resourceGroup, "rg-test")
        XCTAssertEqual(vault.properties.vaultUri, "https://my-vault.vault.azure.net/")
    }

    func testSecretPropertiesParsing() throws {
        let json = """
        {
            "id": "https://my-vault.vault.azure.net/secrets/my-secret",
            "attributes": {
                "enabled": true,
                "created": 1704067200,
                "updated": 1704067200
            },
            "contentType": "application/json"
        }
        """

        let data = json.data(using: .utf8)!
        let secret = try JSONDecoder().decode(SecretProperties.self, from: data)

        XCTAssertEqual(secret.name, "my-secret")
        XCTAssertEqual(secret.contentType, "application/json")
        XCTAssertTrue(secret.attributes.enabled)
    }

    func testSecretNameExtraction() {
        let secretId = "https://my-vault.vault.azure.net/secrets/my-secret"
        let secret = SecretProperties(
            id: secretId,
            attributes: SecretAttributes(enabled: true, created: nil, updated: nil, expires: nil, notBefore: nil),
            contentType: nil
        )

        XCTAssertEqual(secret.name, "my-secret")
        XCTAssertEqual(secret.vaultUri, "https://my-vault.vault.azure.net")
    }

    func testAzureAccountInitials() {
        let account1 = AzureAccount(
            id: "1",
            displayName: "John Doe",
            email: "john@example.com",
            tenantId: "tenant-1"
        )
        XCTAssertEqual(account1.initials, "JD")

        let account2 = AzureAccount(
            id: "2",
            displayName: "Alice",
            email: "alice@example.com",
            tenantId: "tenant-2"
        )
        XCTAssertEqual(account2.initials, "AL")
    }
}

// MARK: - Mock Auth Manager for Testing

final class MockAuthManager: AuthManager, @unchecked Sendable {
    var shouldFail = false
    var mockAccount = AzureAccount(
        id: "mock-id",
        displayName: "Test User",
        email: "test@example.com",
        tenantId: "mock-tenant"
    )

    func signIn() async throws -> AzureAccount {
        if shouldFail {
            throw AuthError.userCancelled
        }
        return mockAccount
    }

    func signOut() async {
        // No-op for mock
    }

    func getAccessToken(for scope: TokenScope) async throws -> String {
        if shouldFail {
            throw AuthError.notSignedIn
        }
        return "mock-access-token"
    }

    func getCachedAccount() async -> AzureAccount? {
        return shouldFail ? nil : mockAccount
    }
}
