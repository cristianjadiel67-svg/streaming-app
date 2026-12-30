import Foundation

enum HTTPClientError: LocalizedError {
    case invalidResponse
    case statusCode(Int)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "El servidor devolvió una respuesta no válida."
        case let .statusCode(code):
            "La solicitud falló (HTTP \(code))."
        }
    }
}

final class HTTPClient {
    static let shared = HTTPClient()

    private init() {}

    func data(for request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw HTTPClientError.invalidResponse
        }
        guard (200...299).contains(response.statusCode) else {
            throw HTTPClientError.statusCode(response.statusCode)
        }
        return data
    }
}
