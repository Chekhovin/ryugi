public enum OpeningStep: Equatable, Sendable {
  case open
  case signIn
  case unavailable
  case expired
  case offline
  case failed
}

public enum ArtifactScreen: Equatable, Sendable {
  case document
  case verify
  case artboard
  case web
}

public enum OpeningRouter {
  public static func step(after outcome: Result<ArtifactType, CloudError>, signedIn: Bool, afterSignIn: Bool) -> OpeningStep {
    switch outcome {
    case .success:
      return .open
    case .failure(let error):
      switch error {
      case .signInRequired where !afterSignIn:
        return .signIn
      case .notFound, .forbidden, .signInRequired:
        return signedIn ? .unavailable : .signIn
      case .linkExpired:
        return .expired
      case .offline:
        return .offline
      case .server, .unreadable:
        return .failed
      }
    }
  }

  public static func load<Value: Sendable>(
    _ artifact: @Sendable () async throws(CloudError) -> Value,
    signedIn: Bool,
    stillSignedIn: @Sendable () async throws(CloudError) -> Void
  ) async -> Result<Value, CloudError> {
    let refusal: CloudError
    do {
      return .success(try await artifact())
    } catch {
      refusal = error
    }
    // The read route answers a dead token as anonymous, so a private artifact looks missing; only the account route says 401.
    guard signedIn, refusal == .notFound || refusal == .forbidden else { return .failure(refusal) }
    do {
      try await stillSignedIn()
    } catch where error == .signInRequired {
      return .failure(.signInRequired)
    } catch {}
    return .failure(refusal)
  }

  public static func screen(for type: ArtifactType, published: Bool) -> ArtifactScreen {
    if type == .verify, !published { return .web }
    return screen(for: type)
  }

  public static func screen(for type: ArtifactType) -> ArtifactScreen {
    switch type {
    case .document: .document
    case .verify: .verify
    case .artboard: .artboard
    default: .web
    }
  }
}
