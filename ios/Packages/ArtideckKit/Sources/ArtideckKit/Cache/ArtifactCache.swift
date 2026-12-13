import Foundation
import SQLite3

public struct CachedArtifact: Sendable {
  public let artifact: Artifact
  public let body: Data
  public let savedAt: Date
}

public struct CachedLiveDocument: Sendable, Equatable {
  public let lineage: String
  public let snapshot: Data
  public let savedAt: Date
}

public final class ArtifactCache: @unchecked Sendable {
  public static let shared: ArtifactCache? = {
    guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
    return ArtifactCache(file: caches.appending(path: "artideck/artifacts.sqlite"))
  }()

  private let db: OpaquePointer
  private let lock = NSLock()
  private let limit: Int
  private let now: @Sendable () -> Date

  public init?(file: URL, limit: Int = 200, now: @escaping @Sendable () -> Date = Date.init) {
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    var handle: OpaquePointer?
    guard sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle else {
      sqlite3_close(handle)
      return nil
    }
    db = handle
    self.limit = limit
    self.now = now
    let schema = """
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS artifacts (
        account TEXT NOT NULL, id TEXT NOT NULL, body BLOB NOT NULL, saved_at REAL NOT NULL, used_at REAL NOT NULL,
        PRIMARY KEY (account, id)
      );
      CREATE TABLE IF NOT EXISTS live_documents (
        account TEXT NOT NULL, id TEXT NOT NULL, lineage TEXT NOT NULL, snapshot BLOB NOT NULL, saved_at REAL NOT NULL,
        PRIMARY KEY (account, id)
      );
      """
    guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK else {
      sqlite3_close(db)
      return nil
    }
  }

  deinit {
    sqlite3_close(db)
  }

  public func artifact(_ id: String, account: String) -> CachedArtifact? {
    let row = locked { () -> (Data, Double)? in
      let found = query("SELECT body, saved_at FROM artifacts WHERE account = ? AND id = ?", [.text(account), .text(id)]) { row in
        (row.blob(0), row.double(1))
      }.first
      if found != nil {
        run("UPDATE artifacts SET used_at = ? WHERE account = ? AND id = ?", [.real(now().timeIntervalSince1970), .text(account), .text(id)])
      }
      return found
    }
    guard let (body, savedAt) = row, let artifact = try? JSONDecoder().decode(Artifact.self, from: body) else { return nil }
    return CachedArtifact(artifact: artifact, body: body, savedAt: Date(timeIntervalSince1970: savedAt))
  }

  public func save(_ body: Data, for id: String, account: String) {
    let time = now().timeIntervalSince1970
    locked {
      run(
        "INSERT OR REPLACE INTO artifacts (account, id, body, saved_at, used_at) VALUES (?, ?, ?, ?, ?)",
        [.text(account), .text(id), .blob(body), .real(time), .real(time)]
      )
      run(
        "DELETE FROM artifacts WHERE account = ? AND id NOT IN (SELECT id FROM artifacts WHERE account = ? ORDER BY used_at DESC LIMIT ?)",
        [.text(account), .text(account), .int(limit)]
      )
      run(
        "DELETE FROM live_documents WHERE account = ? AND id NOT IN (SELECT id FROM artifacts WHERE account = ?)",
        [.text(account), .text(account)]
      )
    }
  }

  public func liveDocument(_ id: String, account: String) -> CachedLiveDocument? {
    locked {
      query("SELECT lineage, snapshot, saved_at FROM live_documents WHERE account = ? AND id = ?", [.text(account), .text(id)]) { row in
        CachedLiveDocument(lineage: row.text(0), snapshot: row.blob(1), savedAt: Date(timeIntervalSince1970: row.double(2)))
      }.first
    }
  }

  public func saveLive(lineage: String, snapshot: Data, for id: String, account: String) {
    let time = now().timeIntervalSince1970
    locked {
      run(
        "INSERT OR REPLACE INTO live_documents (account, id, lineage, snapshot, saved_at) VALUES (?, ?, ?, ?, ?)",
        [.text(account), .text(id), .text(lineage), .blob(snapshot), .real(time)]
      )
    }
  }

  public func remove(_ id: String, account: String) {
    locked {
      run("DELETE FROM artifacts WHERE account = ? AND id = ?", [.text(account), .text(id)])
      run("DELETE FROM live_documents WHERE account = ? AND id = ?", [.text(account), .text(id)])
    }
  }

  public func forget(account: String) {
    locked {
      run("DELETE FROM artifacts WHERE account = ?", [.text(account)])
      run("DELETE FROM live_documents WHERE account = ?", [.text(account)])
    }
  }

  private enum Value {
    case text(String)
    case blob(Data)
    case real(Double)
    case int(Int)
  }

  private struct Row {
    let statement: OpaquePointer

    func text(_ column: Int32) -> String {
      sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
    }

    func blob(_ column: Int32) -> Data {
      let count = Int(sqlite3_column_bytes(statement, column))
      guard count > 0, let bytes = sqlite3_column_blob(statement, column) else { return Data() }
      return Data(bytes: bytes, count: count)
    }

    func double(_ column: Int32) -> Double {
      sqlite3_column_double(statement, column)
    }
  }

  private func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  private func prepare(_ sql: String, _ values: [Value]) -> OpaquePointer? {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    for (index, value) in values.enumerated() {
      let position = Int32(index + 1)
      switch value {
      case .text(let text): sqlite3_bind_text(statement, position, text, -1, transient)
      case .blob(let data):
        _ = data.withUnsafeBytes { sqlite3_bind_blob(statement, position, $0.baseAddress, Int32($0.count), transient) }
      case .real(let number): sqlite3_bind_double(statement, position, number)
      case .int(let number): sqlite3_bind_int64(statement, position, Int64(number))
      }
    }
    return statement
  }

  private func run(_ sql: String, _ values: [Value]) {
    guard let statement = prepare(sql, values) else { return }
    defer { sqlite3_finalize(statement) }
    sqlite3_step(statement)
  }

  private func query<T>(_ sql: String, _ values: [Value], _ read: (Row) -> T) -> [T] {
    guard let statement = prepare(sql, values) else { return [] }
    defer { sqlite3_finalize(statement) }
    var rows: [T] = []
    while sqlite3_step(statement) == SQLITE_ROW { rows.append(read(Row(statement: statement))) }
    return rows
  }
}
