import Foundation

public enum Revalidation: Equatable, Sendable {
  case refresh
  case reopen
  case keep
  case drop
}

extension OpeningRouter {
  public static func opensFromCache(_ screen: ArtifactScreen) -> Bool {
    screen == .document
  }

  public static func revalidation(after outcome: Result<ArtifactScreen, CloudError>, shown: ArtifactScreen) -> Revalidation {
    switch outcome {
    case .success(let screen):
      return screen == shown ? .refresh : .reopen
    case .failure(.offline), .failure(.server), .failure(.unreadable):
      return .keep
    case .failure:
      return .drop
    }
  }
}

public enum ContentAddress {
  public static func stableKey(for url: URL) -> String? {
    let versioned = /^\/([A-Za-z0-9_-]{1,64})\/(\d{1,9}(?:\.\d{1,9})?)\/\d+\.(?:owner|public|key)\.[A-Za-z0-9_-]+\/(.+)$/
    guard let host = url.host(), let match = url.path(percentEncoded: true).wholeMatch(of: versioned) else { return nil }
    return "\(host)/\(match.1)/\(match.2)/\(match.3)"
  }
}
