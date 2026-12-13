import Foundation

public protocol HTTPTransport: Sendable {
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension URLSession: HTTPTransport {
  public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let (data, response) = try await data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return (data, http)
  }
}

public enum CloudError: Error, Equatable, Sendable {
  case signInRequired
  case forbidden
  case notFound
  case linkExpired
  case server(status: Int, code: String?)
  case offline
  case unreadable
}

public final class CloudClient: Sendable {
  public typealias TokenSource = @Sendable () async -> String?

  let origin: URL
  let transport: HTTPTransport
  let token: TokenSource

  public init(origin: URL = Cloud.origin, transport: HTTPTransport = URLSession.shared, token: @escaping TokenSource) {
    self.origin = origin
    self.transport = transport
    self.token = token
  }

  public func artifact(_ link: ArtifactLink) async throws(CloudError) -> Artifact {
    try await fetchArtifact(link).artifact
  }

  public func fetchArtifact(_ link: ArtifactLink) async throws(CloudError) -> FetchedArtifact {
    let body = try await exchange(request("/api/a/\(link.id)", method: "GET", query: link.key.map { [URLQueryItem(name: "key", value: $0)] } ?? []))
    guard let artifact = try? JSONDecoder().decode(Artifact.self, from: body) else { throw .unreadable }
    return FetchedArtifact(artifact: artifact, body: body)
  }

  public func checkSignIn() async throws(CloudError) {
    _ = try await exchange(request("/api/me", method: "GET"))
  }

  func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws(CloudError) -> T {
    try await send(request(path, method: "GET", query: query))
  }

  func request(
    _ path: String,
    method: String,
    query: [URLQueryItem] = [],
    body: Data? = nil,
    authorized: Bool = true
  ) async -> URLRequest {
    var parts = URLComponents(url: origin, resolvingAgainstBaseURL: false)!
    parts.percentEncodedPath = path
    if !query.isEmpty { parts.queryItems = query }
    var request = URLRequest(url: parts.url!)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    if authorized, let token = await token() {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    return request
  }

  func send<T: Decodable>(_ request: URLRequest) async throws(CloudError) -> T {
    let data = try await exchange(request)
    do {
      return try JSONDecoder().decode(T.self, from: data)
    } catch {
      throw .unreadable
    }
  }

  func exchange(_ request: URLRequest) async throws(CloudError) -> Data {
    let data: Data
    let response: HTTPURLResponse
    do {
      (data, response) = try await transport.send(request)
    } catch {
      throw .offline
    }
    switch response.statusCode {
    case 200..<300: return data
    case 401: throw .signInRequired
    case 403: throw .forbidden
    case 404: throw .notFound
    case 410: throw .linkExpired
    default:
      let code = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.code
      throw .server(status: response.statusCode, code: code)
    }
  }
}

public struct FetchedArtifact: Sendable {
  public let artifact: Artifact
  public let body: Data
}

private struct ErrorBody: Decodable {
  let code: String?
}
