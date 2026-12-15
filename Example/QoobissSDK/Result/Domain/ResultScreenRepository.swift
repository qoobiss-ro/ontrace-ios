import Foundation

public struct ResultError: Error, Codable {
    let message: String
    
    init(message: String) {
        self.message = message
    }
}

protocol ResultRepositoryProtocol {
    func getResult(requestId: String ,completion: @escaping (Result<ValidationResponse, ResultError>) -> Void)
}

class ResultRepository: ResultRepositoryProtocol {
    
    private let decryptionUseCase = DecryptResponseUseCase()
    /// Production host for `Secrets.clientId`, `Secrets.clientSecret`, and `Secrets.decryptionKey`.
    private let baseURL = "https://eu-api.ontrace.online/api/v2/"
    
    func getResult(requestId: String, completion: @escaping (Result<ValidationResponse, ResultError>) -> Void) {
        requestAccessToken(orderId: requestId) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let accessToken):
                self.fetchResult(orderId: requestId, accessToken: accessToken, completion: completion)
            }
        }
    }
    
    private func requestAccessToken(orderId: String, completion: @escaping (Result<String, ResultError>) -> Void) {
        guard let url = URL(string: baseURL + "token/client") else {
            completion(.failure(ResultError(message: "Invalid token URL")))
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = [
            "clientId": Secrets.clientId,
            "clientSecret": Secrets.clientSecret,
            "orderId": orderId
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error {
                completion(.failure(ResultError(message: error.localizedDescription)))
                return
            }
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let accessToken = json["access_token"] as? String,
                  !accessToken.isEmpty else {
                completion(.failure(ResultError(message: "Could not read access token")))
                return
            }
            completion(.success(accessToken))
        }.resume()
    }
    
    private func fetchResult(orderId: String, accessToken: String, completion: @escaping (Result<ValidationResponse, ResultError>) -> Void) {
        var components = URLComponents(string: baseURL + "validation/identity/result")
        components?.queryItems = [URLQueryItem(name: "orderId", value: orderId)]
        guard let url = components?.url else {
            completion(.failure(ResultError(message: "Invalid result URL")))
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failure(ResultError(message: error.localizedDescription)))
                return
            }
            let status = (response as? HTTPURLResponse)?.statusCode
            let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            print("Result response status: \(status.map(String.init) ?? "none")")
            print("Result response body:\n\(body.prefix(100))")
            guard let data else {
                completion(.failure(ResultError(message: "Empty result response")))
                return
            }
            self.parseResponse(data, completion: completion)
        }.resume()
    }
    
    private func parseResponse(_ data: Data, completion: @escaping (Result<ValidationResponse, ResultError>) -> Void) {
        let stringResponse = String(data: data, encoding: .utf8)
        let decrypted = self.decryptionUseCase.call(inputText: stringResponse ?? "")

        if let decrypted {
            print("Decrypted result preview (first 100 characters):\n\(decrypted.prefix(100))")
        }

        let decryptedRaw = decrypted?.extractJSONPart()
        guard let dataForJsonParsing = decryptedRaw?.data(using: .utf8) else {
            completion(.failure(ResultError(message: "Could not decrypt content")))
            return
        }
        let jsonData = normalizedResultJSON(dataForJsonParsing)
        do {
            let response = try JSONDecoder().decode(ValidationResponse.self, from: jsonData)
            completion(.success(response))
        } catch {
            print("Result JSON decode failed: \(error)")
            completion(.failure(ResultError(message: "Could not do json parsing for content")))
        }
    }

    /// In-progress results use PascalCase (`Report`, `Order`, `Id`, `Status`). The model uses camelCase.
    /// Leave a legacy `ValidationData` body unchanged because its keys are not simple PascalCase.
    private func normalizedResultJSON(_ data: Data) -> Data {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["ValidationData"] == nil,
              object["validationData"] == nil,
              let normalized = normalizingJSONKeys(object) as? [String: Any],
              let rewritten = try? JSONSerialization.data(withJSONObject: normalized) else {
            return data
        }
        return rewritten
    }

    private func normalizingJSONKeys(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            var normalized: [String: Any] = [:]
            for (key, nested) in dictionary {
                normalized[camelCasingFirstLetter(key)] = normalizingJSONKeys(nested)
            }
            return normalized
        }
        if let array = value as? [Any] {
            return array.map(normalizingJSONKeys)
        }
        return value
    }

    private func camelCasingFirstLetter(_ key: String) -> String {
        guard let first = key.utf8.first, (65...90).contains(first) else { return key }
        return String(UnicodeScalar(first + 32)) + key.dropFirst()
    }
}

