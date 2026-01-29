import Foundation

// MARK: - Authentication Errors

enum AuthError: LocalizedError {
    case notSignedIn
    case userCancelled
    case tokenAcquisitionFailed(String)
    case invalidAccount
    case keychainError(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return "You are not signed in. Please sign in to continue."
        case .userCancelled:
            return "Sign in was cancelled."
        case .tokenAcquisitionFailed(let message):
            return "Failed to acquire access token: \(message)"
        case .invalidAccount:
            return "Invalid account information."
        case .keychainError(let message):
            return "Keychain error: \(message)"
        }
    }
}

// MARK: - API Errors

enum APIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case networkError(String)
    case unauthorized
    case forbidden(String)
    case notFound(String)
    case conflict(String)
    case rateLimited
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL."
        case .invalidResponse:
            return "Invalid response from server."
        case .httpError(let statusCode, let message):
            return "HTTP error \(statusCode): \(message)"
        case .decodingError(let message):
            return "Failed to decode response: \(message)"
        case .networkError(let message):
            return "Network error: \(message)"
        case .unauthorized:
            return "Session expired. Please sign in again."
        case .forbidden(let message):
            return "Access denied: \(message)"
        case .notFound(let message):
            return "Not found: \(message)"
        case .conflict(let message):
            return "Conflict: \(message)"
        case .rateLimited:
            return "Rate limited. Please try again later."
        case .serverError(let message):
            return "Server error: \(message)"
        }
    }

    static func from(statusCode: Int, message: String) -> APIError {
        switch statusCode {
        case 401:
            return .unauthorized
        case 403:
            return .forbidden(message)
        case 404:
            return .notFound(message)
        case 409:
            return .conflict(message)
        case 429:
            return .rateLimited
        case 500...599:
            return .serverError(message)
        default:
            return .httpError(statusCode: statusCode, message: message)
        }
    }
}

// MARK: - Key Vault Specific Errors

enum KeyVaultError: LocalizedError {
    case vaultNotFound(String)
    case secretNotFound(String)
    case secretDisabled(String)
    case accessDenied(String)
    case softDeleteEnabled(String)

    var errorDescription: String? {
        switch self {
        case .vaultNotFound(let name):
            return "Key Vault '\(name)' not found."
        case .secretNotFound(let name):
            return "Secret '\(name)' not found."
        case .secretDisabled(let name):
            return "Secret '\(name)' is disabled."
        case .accessDenied(let message):
            return "Access denied: \(message)"
        case .softDeleteEnabled(let name):
            return "Cannot permanently delete '\(name)' - soft delete is enabled."
        }
    }
}
