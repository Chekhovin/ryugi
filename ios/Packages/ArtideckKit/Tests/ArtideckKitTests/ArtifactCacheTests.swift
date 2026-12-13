@testable import ArtideckKit
import Foundation
import Testing

struct ArtifactCacheTests {
  private final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
  }

  private func cache(limit: Int = 200, clock: Clock = Clock()) throws -> (ArtifactCache, URL) {
    let file = FileManager.default.temporaryDirectory.appending(path: "artifact-cache-\(UUID().uuidString).sqlite")
    let now: @Sendable () -> Date = { clock.now }
    let cache = ArtifactCache(file: file, limit: limit, now: now)
    return (try #require(cache), file)
  }

  private func body(_ title: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "artifact-document", withExtension: "json", subdirectory: "Fixtures"))
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    json["title"] = title
    return try JSONSerialization.data(withJSONObject: json)
  }

  @Test func aSavedArtifactReadsBackOnlyForTheAccountThatSavedIt() throws {
    let (cache, _) = try cache()
    cache.save(try body("Retry policy"), for: "a1", account: "alice")
    let cached = try #require(cache.artifact("a1", account: "alice"))
    #expect(cached.artifact.title == "Retry policy")
    #expect(cached.artifact.type == .document)
    #expect(cache.artifact("a1", account: "bob") == nil)
    #expect(cache.artifact("a2", account: "alice") == nil)
  }

  @Test func savingAgainReplacesTheEarlierCopy() throws {
    let (cache, _) = try cache()
    cache.save(try body("First"), for: "a1", account: "alice")
    cache.save(try body("Second"), for: "a1", account: "alice")
    #expect(cache.artifact("a1", account: "alice")?.artifact.title == "Second")
  }

  @Test func aBodyThatNoLongerDecodesIsTreatedAsMissing() throws {
    let (cache, _) = try cache()
    cache.save(Data("{\"type\":1}".utf8), for: "a1", account: "alice")
    #expect(cache.artifact("a1", account: "alice") == nil)
  }

  @Test func aLiveDocumentKeepsItsLineageSnapshotAndWhenItWasSaved() throws {
    let clock = Clock()
    let (cache, _) = try cache(clock: clock)
    cache.saveLive(lineage: "1@42", snapshot: Data([1, 2, 3]), for: "a1", account: "alice")
    let live = try #require(cache.liveDocument("a1", account: "alice"))
    #expect(live.lineage == "1@42")
    #expect(live.snapshot == Data([1, 2, 3]))
    #expect(live.savedAt == clock.now)
    #expect(cache.liveDocument("a1", account: "bob") == nil)
  }

  @Test func whatWasSavedSurvivesReopeningTheFile() throws {
    let (cache, file) = try cache()
    cache.save(try body("Kept"), for: "a1", account: "alice")
    cache.saveLive(lineage: "1@42", snapshot: Data([9]), for: "a1", account: "alice")
    let reopened = try #require(ArtifactCache(file: file))
    #expect(reopened.artifact("a1", account: "alice")?.artifact.title == "Kept")
    #expect(reopened.liveDocument("a1", account: "alice")?.snapshot == Data([9]))
  }

  @Test func forgettingAnAccountDropsEverythingItSaved() throws {
    let (cache, _) = try cache()
    cache.save(try body("Mine"), for: "a1", account: "alice")
    cache.saveLive(lineage: "1@42", snapshot: Data([1]), for: "a1", account: "alice")
    cache.save(try body("Theirs"), for: "a1", account: "bob")
    cache.forget(account: "alice")
    #expect(cache.artifact("a1", account: "alice") == nil)
    #expect(cache.liveDocument("a1", account: "alice") == nil)
    #expect(cache.artifact("a1", account: "bob") != nil)
  }

  @Test func removingAnArtifactDropsItsBodyAndLiveCopy() throws {
    let (cache, _) = try cache()
    cache.save(try body("Gone"), for: "a1", account: "alice")
    cache.saveLive(lineage: "1@42", snapshot: Data([1]), for: "a1", account: "alice")
    cache.remove("a1", account: "alice")
    #expect(cache.artifact("a1", account: "alice") == nil)
    #expect(cache.liveDocument("a1", account: "alice") == nil)
  }

  @Test func pastTheLimitTheLeastRecentlyOpenedArtifactsGo() throws {
    let clock = Clock()
    let (cache, _) = try cache(limit: 2, clock: clock)
    for id in ["a1", "a2"] {
      cache.save(try body(id), for: id, account: "alice")
      cache.saveLive(lineage: "1@1", snapshot: Data([1]), for: id, account: "alice")
      clock.now += 1
    }
    _ = cache.artifact("a1", account: "alice")
    clock.now += 1
    cache.save(try body("a3"), for: "a3", account: "alice")
    #expect(cache.artifact("a1", account: "alice") != nil)
    #expect(cache.artifact("a2", account: "alice") == nil)
    #expect(cache.liveDocument("a2", account: "alice") == nil)
    #expect(cache.artifact("a3", account: "alice") != nil)
  }
}
