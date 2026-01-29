import Foundation

// MARK: - Tenant Model

struct Tenant: Identifiable, Codable {
    let id: String
    let tenantId: String
    let displayName: String?
    let defaultDomain: String?
}

// MARK: - Protocol

protocol SubscriptionManager: Sendable {
    func listSubscriptions(accessToken: String) async throws -> [Subscription]
    func listTenants(accessToken: String) async throws -> [Tenant]
}

// MARK: - Implementation

final class AzureSubscriptionManager: SubscriptionManager, @unchecked Sendable {
    private static let baseURL = "https://management.azure.com"
    private static let apiVersion = "2022-12-01"

    private let apiClient = APIClient.shared

    func listTenants(accessToken: String) async throws -> [Tenant] {
        guard let url = URL(string: "\(Self.baseURL)/tenants") else {
            throw APIError.invalidURL
        }

        debugLog("Fetching tenants from: \(url.absoluteString)")

        do {
            let tenants: [Tenant] = try await apiClient.getAllPages(
                initialURL: url,
                accessToken: accessToken,
                apiVersion: Self.apiVersion
            )

            debugLog("Found \(tenants.count) tenants:")
            for tenant in tenants {
                debugLog("- \(tenant.displayName ?? "Unknown") (ID: \(tenant.tenantId))")
            }

            return tenants
        } catch {
            debugLog("Error fetching tenants: \(error)")
            throw error
        }
    }

    func listSubscriptions(accessToken: String) async throws -> [Subscription] {
        guard let url = URL(string: "\(Self.baseURL)/subscriptions") else {
            throw APIError.invalidURL
        }

        debugLog("Fetching subscriptions from: \(url.absoluteString)")
        debugLog("Token prefix: \(String(accessToken.prefix(20)))...")

        do {
            let subscriptions: [Subscription] = try await apiClient.getAllPages(
                initialURL: url,
                accessToken: accessToken,
                apiVersion: Self.apiVersion
            )

            debugLog("Raw subscriptions count: \(subscriptions.count)")
            for sub in subscriptions {
                debugLog("- \(sub.displayName) (state: \(sub.state))")
            }

            // Return all subscriptions (not just enabled) to see what's available
            let sorted = subscriptions
                .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

            debugLog("Returning \(sorted.count) subscriptions")
            return sorted
        } catch {
            debugLog("Error fetching subscriptions: \(error)")
            throw error
        }
    }
}
