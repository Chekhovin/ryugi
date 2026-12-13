@testable import ArtideckKit
import Foundation
import Testing

struct CachedOpeningTests {
  @Test func aFreshCopyOfTheSameKindRefreshesTheScreenAlreadyShown() {
    #expect(OpeningRouter.revalidation(after: .success(.document), shown: .document) == .refresh)
  }

  @Test func aFreshCopyThatNowNeedsAnotherScreenReopens() {
    #expect(OpeningRouter.revalidation(after: .success(.web), shown: .document) == .reopen)
  }

  @Test(arguments: [CloudError.offline, .server(status: 503, code: nil), .unreadable])
  func whenCloudCannotAnswerTheSavedCopyStays(error: CloudError) {
    #expect(OpeningRouter.revalidation(after: .failure(error), shown: .document) == .keep)
  }

  @Test(arguments: [CloudError.notFound, .forbidden, .signInRequired, .linkExpired])
  func whenCloudRefusesTheSavedCopyIsDroppedAndTheRefusalShown(error: CloudError) {
    #expect(OpeningRouter.revalidation(after: .failure(error), shown: .document) == .drop)
  }

  @Test func onlyDocumentsOpenFromTheSavedCopy() {
    #expect(OpeningRouter.opensFromCache(.document))
    #expect(!OpeningRouter.opensFromCache(.artboard))
    #expect(!OpeningRouter.opensFromCache(.web))
    #expect(!OpeningRouter.opensFromCache(.verify))
  }

  @Test func fetchingKeepsTheBytesTheServerSentSoTheyCanBeSaved() async throws {
    let url = try #require(Bundle.module.url(forResource: "artifact-document", withExtension: "json", subdirectory: "Fixtures"))
    let json = try Data(contentsOf: url)
    let client = CloudClient(transport: StubTransport([(200, json)]), token: { "t" })
    let fetched = try await client.fetchArtifact(ArtifactLink(id: "0123456789abcdefghijK"))
    #expect(fetched.body == json)
    #expect(fetched.artifact.title == "Retry policy")
  }

  @Test func versionedContentKeepsOneAddressAcrossGrantWindows() throws {
    let early = try #require(URL(string: "https://content.artideck.dev/a1B2/7/1800000000.owner.sigA/assets/shot.png"))
    let late = try #require(URL(string: "https://content.artideck.dev/a1B2/7/1800021600.owner.sigB/assets/shot.png"))
    let shared = try #require(URL(string: "https://content.artideck.dev/a1B2/7/1800000000.key.sigC/assets/shot.png"))
    #expect(ContentAddress.stableKey(for: early) == "content.artideck.dev/a1B2/7/assets/shot.png")
    #expect(ContentAddress.stableKey(for: late) == ContentAddress.stableKey(for: early))
    #expect(ContentAddress.stableKey(for: shared) == ContentAddress.stableKey(for: early))
  }

  @Test func liveAndOtherAddressesHaveNoStableKey() throws {
    #expect(ContentAddress.stableKey(for: try #require(URL(string: "https://content.artideck.dev/a1B2/live/1800000000.owner.sig/assets/shot.png"))) == nil)
    #expect(ContentAddress.stableKey(for: try #require(URL(string: "https://example.com/shot.png"))) == nil)
    #expect(ContentAddress.stableKey(for: try #require(URL(string: "https://content.artideck.dev/a1B2/7.2/1800000000.public.sig/a/b.png"))) == "content.artideck.dev/a1B2/7.2/a/b.png")
  }
}
