import Foundation
import Lexical
import Loro
import LoroBinding

@MainActor
public final class LiveEditing {
  public let sync: LiveSync
  private let binding: LoroBinding
  private let base: ContentBase

  public var onError: ((Error) -> Void)? {
    get { binding.onError }
    set { binding.onError = newValue }
  }

  public var contentBase: URL? {
    get { base.url }
    set { base.url = newValue }
  }

  public var lineage: String? { binding.lineage }

  public init(editor: Editor, snapshot: Data, contentBase: URL?, transport: LiveDocumentTransport) throws {
    let doc = LoroDoc()
    doc.setRecordTimestamp(record: true)
    _ = try doc.import(bytes: snapshot)
    let base = ContentBase(url: contentBase)
    self.base = base
    binding = try LoroBinding(editor: editor, doc: doc, codec: DocumentEditor.loroCodec { base.url }, commitMessage: Revision.human)
    sync = LiveSync(binding: binding, transport: transport)
  }

  public func snapshot() -> Data? {
    try? binding.doc.export(mode: .snapshot)
  }

  public func sign(_ author: RevisionAuthor?) {
    binding.commitMessage = Revision.message(Revision.human, author: author)
  }

  public func dispose() {
    sync.dispose()
    binding.dispose()
  }
}

@MainActor
private final class ContentBase {
  var url: URL?

  init(url: URL?) {
    self.url = url
  }
}
