import Foundation
import os.log

private let logger = Logger(subsystem: "com.keyvaulteditor", category: "APIClient")

// Simple file logging for debugging
func debugLog(_ message: String) {
    let logFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("kve-debug.log")
    let timestamp = ISO8601DateFormatter().string(from: Date())
    let line = "[\(timestamp)] \(message)\n"
    if let data = line.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: logFile.path) {
            if let handle = try? FileHandle(forWritingTo: logFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            }
        } else {
            try? data.write(to: logFile)
        }
    }
}

/// Generic API client for making authenticated HTTP requests to Azure APIs
actor APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)

        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    // MARK: - GET Request

    func get<T: Decodable>(
        url: URL,
        accessToken: String,
        apiVersion: String? = nil
    ) async throws -> T {
        let request = makeRequest(url: url, method: "GET", accessToken: accessToken, apiVersion: apiVersion)

        let (data, response) = try await session.data(for: request)
        return try handleResponse(data: data, response: response)
    }

    // MARK: - PUT Request

    func put<T: Decodable, Body: Encodable>(
        url: URL,
        body: Body,
        accessToken: String,
        apiVersion: String? = nil
    ) async throws -> T {
        var request = makeRequest(url: url, method: "PUT", accessToken: accessToken, apiVersion: apiVersion)
        request.httpBody = try encoder.encode(body)

        let (data, response) = try await session.data(for: request)
        return try handleResponse(data: data, response: response)
    }

    // MARK: - DELETE Request

    func delete(
        url: URL,
        accessToken: String,
        apiVersion: String? = nil
    ) async throws {
        let request = makeRequest(url: url, method: "DELETE", accessToken: accessToken, apiVersion: apiVersion)

        let (data, response) = try await session.data(for: request)
        try handleDeleteResponse(data: data, response: response)
    }

    // MARK: - Helpers

    private func makeRequest(
        url: URL,
        method: String,
        accessToken: String,
        apiVersion: String?
    ) -> URLRequest {
        var finalURL = url

        // Add api-version query parameter if provided
        if let apiVersion = apiVersion {
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            var queryItems = components.queryItems ?? []
            queryItems.append(URLQueryItem(name: "api-version", value: apiVersion))
            components.queryItems = queryItems
            finalURL = components.url!
        }

        var request = URLRequest(url: finalURL)
        request.httpMethod = method
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        return request
    }

    private func handleResponse<T: Decodable>(data: Data, response: URLResponse) throws -> T {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        debugLog("Response status: \(httpResponse.statusCode)")
        debugLog("Response URL: \(httpResponse.url?.absoluteString ?? "unknown")")

        // Log raw response for debugging
        if let responseString = String(data: data, encoding: .utf8) {
            debugLog("Raw response (first 2000 chars): \(String(responseString.prefix(2000)))")
        }

        guard 200..<300 ~= httpResponse.statusCode else {
            let errorMessage = parseErrorMessage(from: data)
            debugLog("Error response: \(errorMessage)")
            throw APIError.from(statusCode: httpResponse.statusCode, message: errorMessage)
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            debugLog("Decoding error: \(error)")
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    private func handleDeleteResponse(data: Data, response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard 200..<300 ~= httpResponse.statusCode else {
            let errorMessage = parseErrorMessage(from: data)
            throw APIError.from(statusCode: httpResponse.statusCode, message: errorMessage)
        }
    }

    private func parseErrorMessage(from data: Data) -> String {
        if let errorResponse = try? decoder.decode(AzureErrorResponse.self, from: data) {
            return errorResponse.error.message
        }
        return String(data: data, encoding: .utf8) ?? "Unknown error"
    }
}

// MARK: - Paginated Request Helper

extension APIClient {
    /// Fetches all pages of a paginated response
    func getAllPages<T: Decodable>(
        initialURL: URL,
        accessToken: String,
        apiVersion: String? = nil
    ) async throws -> [T] where T: Decodable {
        var allItems: [T] = []
        var nextLink: String? = nil

        // First request
        let firstPage: PaginatedResponse<T> = try await get(
            url: initialURL,
            accessToken: accessToken,
            apiVersion: apiVersion
        )
        allItems.append(contentsOf: firstPage.value)
        nextLink = firstPage.nextLink

        // Fetch remaining pages
        while let link = nextLink, let url = URL(string: link) {
            let page: PaginatedResponse<T> = try await get(
                url: url,
                accessToken: accessToken,
                apiVersion: nil // nextLink includes api-version
            )
            allItems.append(contentsOf: page.value)
            nextLink = page.nextLink
        }

        return allItems
    }
}

/// Generic paginated response wrapper
struct PaginatedResponse<T: Decodable>: Decodable {
    let value: [T]
    let nextLink: String?
}
