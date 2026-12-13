import ArtideckKit
@testable import ArtideckDocument
import Foundation
import Lexical
import Loro
import LoroBinding
import Testing

@MainActor
struct LiveEditingTests {
  private func seed() throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "loro-seed", withExtension: "bin", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
  }

  private func hub(_ bytes: Data) throws -> (Editor, LoroBinding) {
    let doc = LoroDoc()
    _ = try doc.import(bytes: bytes)
    let editor = DocumentEditor.headless()
    return (editor, try LoroBinding(editor: editor, doc: doc, codec: DocumentEditor.loroCodec(contentBase: nil)))
  }

  private func blockKeys(_ editor: Editor) throws -> [NodeKey] {
    var keys: [NodeKey] = []
    try editor.read { keys = getRoot()?.getChildren().map { $0.getKey() } ?? [] }
    return keys
  }

  private func introText(_ editor: Editor) throws -> String {
    var text = ""
    try editor.read { text = getRoot()?.getChildren()[1].getTextContent() ?? "" }
    return text
  }

  private func append(_ suffix: String, to editor: Editor) throws {
    try editor.update {
      let block = try #require(getRoot()?.getChildren()[1] as? ElementNode)
      let text = try #require(block.getChildren().first as? TextNode)
      try text.setText(text.getTextPart() + suffix)
    }
  }

  @Test func aCopyRestoredFromASavedSnapshotTakesTheHubsNewerStateOntoTheBlocksAlreadyShown() async throws {
    let saved = try seed()
    let (hubEditor, hubBinding) = try hub(saved)
    try append("新", to: hubEditor)
    let transport = FakeLiveTransport(LiveDocumentState(lineage: try #require(hubBinding.lineage), snapshot: try hubBinding.doc.export(mode: .snapshot)))
    let editor = DocumentEditor.headless()
    let live = try LiveEditing(editor: editor, snapshot: saved, contentBase: nil, transport: transport)
    let shown = try blockKeys(editor)
    #expect(live.lineage == hubBinding.lineage)
    #expect(try introText(editor).contains("新") == false)

    live.sync.start()
    await settle()

    #expect(try introText(editor).contains("新"))
    #expect(try blockKeys(editor) == shown)
  }

  @Test func theSnapshotItSavesOpensAsTheDocumentItHad() throws {
    let transport = FakeLiveTransport(LiveDocumentState(lineage: "", snapshot: Data()))
    let editor = DocumentEditor.headless()
    let live = try LiveEditing(editor: editor, snapshot: try seed(), contentBase: nil, transport: transport)
    try append("改", to: editor)
    let saved = try #require(live.snapshot())

    let reopened = DocumentEditor.headless()
    let again = try LiveEditing(editor: reopened, snapshot: saved, contentBase: nil, transport: transport)
    #expect(try introText(reopened).contains("改"))
    #expect(again.lineage == live.lineage)
  }

  @Test func imagesThatArriveAfterTheContentBaseChangesResolveAgainstTheNewOne() async throws {
    let (hubEditor, hubBinding) = try hub(try seed())
    let saved = try hubBinding.doc.export(mode: .snapshot)
    try hubEditor.update {
      let image = ImageNode(fields: ["src": "assets/shot.png", "altText": "", "width": 100, "height": 50], source: nil, key: nil)
      try getRoot()?.append([image])
    }
    let transport = FakeLiveTransport(LiveDocumentState(lineage: try #require(hubBinding.lineage), snapshot: try hubBinding.doc.export(mode: .snapshot)))
    let editor = DocumentEditor.headless()
    let live = try LiveEditing(editor: editor, snapshot: saved, contentBase: URL(string: "https://content.artideck.dev/a1/live/1.owner.old/"), transport: transport)

    live.contentBase = URL(string: "https://content.artideck.dev/a1/live/2.owner.new/")
    live.sync.start()
    await settle()

    try editor.read {
      let image = try #require(getRoot()?.getChildren().last as? ImageNode)
      #expect(image.source == URL(string: "https://content.artideck.dev/a1/live/2.owner.new/assets/shot.png"))
    }
  }
}
