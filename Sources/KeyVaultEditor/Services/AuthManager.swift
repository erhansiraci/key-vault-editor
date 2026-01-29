import Foundation
@preconcurrency import MSAL

// MARK: - Token Scope

enum TokenScope: Hashable {
    case management
    case keyVault(String)

    var scopes: [String] {
        switch self {
        case .management:
            return ["https://management.azure.com/.default"]
        case .keyVault:
            return ["https://vault.azure.net/.default"]
        }
    }

    var cacheKey: String {
        switch self {
        case .management:
            return "management"
        case .keyVault:
            return "keyvault"
        }
    }
}

// MARK: - Azure Directory (Tenant)

struct AzureDirectory: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let displayName: String

    var authorityURL: URL {
        URL(string: "https://login.microsoftonline.com/\(id)")!
    }

    static let common = AzureDirectory(id: "common", displayName: "All Directories (Common)")
    static let organizations = AzureDirectory(id: "organizations", displayName: "Organizations Only")
}

// MARK: - Auth Manager Protocol

protocol AuthManager: Sendable {
    func signIn(directory: AzureDirectory) async throws -> AzureAccount
    func signOut() async
    func getAccessToken(for scope: TokenScope) async throws -> String
    func getCachedAccount() async -> AzureAccount?
}

// MARK: - Well-known Azure Client IDs

enum AzureClientApp: String, CaseIterable, Identifiable {
    case azurePowerShell = "1950a258-227b-4e31-a9cf-717495945fc2"
    case azureCLI = "04b07795-8ddb-461a-bbee-02f9e1bf7b74"
    case visualStudio = "872cd9fa-d31f-45e0-9eab-6e460a02d1f1"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .azurePowerShell: return "Azure PowerShell"
        case .azureCLI: return "Azure CLI"
        case .visualStudio: return "Visual Studio"
        }
    }

    var redirectUri: String {
        return "urn:ietf:wg:oauth:2.0:oob"
    }
}

// MARK: - Cached Token

private struct CachedToken {
    let accessToken: String
    let expiresOn: Date

    var isValid: Bool {
        return expiresOn.timeIntervalSinceNow > 300
    }
}

// MARK: - Azure Auth Manager Implementation

final class AzureAuthManager: AuthManager, @unchecked Sendable {
    private var clientApp: AzureClientApp
    private var customClientId: String?

    private var application: MSALPublicClientApplication?
    private var currentAccount: MSALAccount?
    private var storedAzureAccount: AzureAccount?
    private var currentDirectory: AzureDirectory = .common

    // In-memory token cache
    private var tokenCache: [String: CachedToken] = [:]

    private let lockQueue = DispatchQueue(label: "com.keyvaulteditor.authmanager.lock")

    init(clientApp: AzureClientApp = .azurePowerShell, customClientId: String? = nil) {
        self.clientApp = clientApp
        self.customClientId = customClientId
        setupApplication(for: .common)
    }

    func updateClientApp(_ app: AzureClientApp) {
        self.clientApp = app
        self.customClientId = nil
        tokenCache.removeAll()
        setupApplication(for: currentDirectory)
    }

    func updateCustomClientId(_ clientId: String) {
        self.customClientId = clientId
        tokenCache.removeAll()
        setupApplication(for: currentDirectory)
    }

    private var effectiveClientId: String {
        customClientId ?? clientApp.rawValue
    }

    private var effectiveRedirectUri: String {
        return "urn:ietf:wg:oauth:2.0:oob"
    }

    private func setupApplication(for directory: AzureDirectory) {
        do {
            let config = MSALPublicClientApplicationConfig(
                clientId: effectiveClientId,
                redirectUri: effectiveRedirectUri,
                authority: try MSALAADAuthority(url: directory.authorityURL)
            )

            config.multipleCloudsSupported = true

            application = try MSALPublicClientApplication(configuration: config)
            currentDirectory = directory
        } catch {
            print("Failed to create MSAL application: \(error)")
        }
    }

    func signIn(directory: AzureDirectory) async throws -> AzureAccount {
        if directory != currentDirectory {
            setupApplication(for: directory)
        }

        guard let application = application else {
            throw AuthError.tokenAcquisitionFailed("MSAL not initialized")
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                let parameters = MSALInteractiveTokenParameters(
                    scopes: TokenScope.management.scopes,
                    webviewParameters: self.makeWebViewParameters()
                )

                parameters.promptType = .selectAccount

                application.acquireToken(with: parameters) { [weak self] result, error in
                    if let error = error as NSError? {
                        if error.domain == MSALErrorDomain,
                           error.code == MSALError.userCanceled.rawValue {
                            continuation.resume(throwing: AuthError.userCancelled)
                        } else {
                            continuation.resume(throwing: AuthError.tokenAcquisitionFailed(error.localizedDescription))
                        }
                        return
                    }

                    guard let result = result else {
                        continuation.resume(throwing: AuthError.tokenAcquisitionFailed("No result"))
                        return
                    }

                    let tenantId = result.tenantProfile.tenantId ?? ""

                    let account = AzureAccount(
                        id: result.account.identifier ?? UUID().uuidString,
                        displayName: result.account.username ?? "Unknown",
                        email: result.account.username ?? "",
                        tenantId: tenantId
                    )

                    self?.lockQueue.sync {
                        self?.currentAccount = result.account
                        self?.storedAzureAccount = account
                        // Cache the token in memory
                        self?.tokenCache[TokenScope.management.cacheKey] = CachedToken(
                            accessToken: result.accessToken,
                            expiresOn: result.expiresOn ?? Date().addingTimeInterval(3600)
                        )
                    }

                    continuation.resume(returning: account)
                }
            }
        }
    }

    func signOut() async {
        lockQueue.sync {
            currentAccount = nil
            storedAzureAccount = nil
            tokenCache.removeAll()
        }
    }

    func getAccessToken(for scope: TokenScope) async throws -> String {
        // Check in-memory cache first
        if let cached = lockQueue.sync(execute: { tokenCache[scope.cacheKey] }), cached.isValid {
            return cached.accessToken
        }

        guard let application = application else {
            throw AuthError.tokenAcquisitionFailed("MSAL not initialized")
        }

        guard let account = lockQueue.sync(execute: { currentAccount }) else {
            throw AuthError.notSignedIn
        }

        // Get new token interactively
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                let parameters = MSALInteractiveTokenParameters(
                    scopes: scope.scopes,
                    webviewParameters: self.makeWebViewParameters()
                )
                parameters.account = account

                application.acquireToken(with: parameters) { [weak self] result, error in
                    if let error = error {
                        continuation.resume(throwing: AuthError.tokenAcquisitionFailed(error.localizedDescription))
                        return
                    }

                    guard let result = result else {
                        continuation.resume(throwing: AuthError.tokenAcquisitionFailed("No result"))
                        return
                    }

                    // Cache the token
                    self?.lockQueue.sync {
                        self?.tokenCache[scope.cacheKey] = CachedToken(
                            accessToken: result.accessToken,
                            expiresOn: result.expiresOn ?? Date().addingTimeInterval(3600)
                        )
                    }

                    continuation.resume(returning: result.accessToken)
                }
            }
        }
    }

    func getCachedAccount() async -> AzureAccount? {
        return lockQueue.sync { storedAzureAccount }
    }

    private func makeWebViewParameters() -> MSALWebviewParameters {
        let webviewParameters = MSALWebviewParameters()
        webviewParameters.webviewType = .authenticationSession

        if let window = NSApplication.shared.keyWindow {
            webviewParameters.parentViewController = window.contentViewController
        }

        return webviewParameters
    }
}
