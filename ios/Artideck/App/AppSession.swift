import ArtideckKit
import Observation
import UIKit

@MainActor
@Observable
final class AppSession {
  static let shared = AppSession(store: AppSession.debugStore() ?? KeychainTokenStore())

  private(set) var account: AppAccount?
  @ObservationIgnored let client: CloudClient
  @ObservationIgnored private let store: TokenStore

  init(store: TokenStore) {
    self.store = store
    self.account = store.load()
    self.client = CloudClient(token: { store.load()?.token })
  }

  func signIn(from window: UIWindow) async throws {
    let signIn = AppSignIn()
    let callback = try await SafariSignIn(anchor: window).callback(for: signIn)
    let account = try await client.redeem(code: try signIn.code(from: callback), pkce: signIn.pkce)
    try store.save(account)
    self.account = account
  }

  func forget() {
    dropSavedCopies()
    try? store.clear()
    account = nil
    WebSessions.shared.clear()
  }

  func signOut() async {
    try? await client.signOut()
    dropSavedCopies()
    try? store.clear()
    account = nil
    WebSessions.shared.clear()
  }

  private func dropSavedCopies() {
    guard let login = account?.login else { return }
    ArtifactCache.shared?.forget(account: login)
  }

  private static func debugStore() -> TokenStore? {
    #if DEBUG
    if let token = ProcessInfo.processInfo.environment["ARTIDECK_TOKEN"] {
      return FixedTokenStore(account: AppAccount(token: token, login: "debug"))
    }
    #endif
    return nil
  }
}

#if DEBUG
private struct FixedTokenStore: TokenStore {
  let account: AppAccount
  func load() -> AppAccount? { account }
  func save(_ account: AppAccount) throws {}
  func clear() throws {}
}
#endif
