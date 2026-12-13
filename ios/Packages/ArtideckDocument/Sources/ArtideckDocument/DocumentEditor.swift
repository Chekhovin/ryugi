import ArtideckKit
import Foundation
import HaklexNodes
import Lexical
import LoroBinding

@MainActor
public enum DocumentEditor {
  public static func config() -> EditorConfig {
    EditorConfig(theme: DocumentTheme.make(), plugins: Haklex.plugins() + [ArtideckNodesPlugin()])
  }

  public static func headless() -> Editor {
    Editor.createHeadless(editorConfig: config())
  }

  public static func load(_ state: JSONValue, contentBase: URL?, into editor: Editor) throws {
    let prepared = DocumentSource.prepare(state, contentBase: contentBase)
    let json = String(decoding: try prepared.data(), as: UTF8.self)
    try editor.setEditorState(try EditorState.fromJSON(json: json, editor: editor))
  }

  public static func loroCodec(contentBase: URL?) -> LoroCodec {
    loroCodec { contentBase }
  }

  public static func loroCodec(contentBase: @escaping () -> URL?) -> LoroCodec {
    LoroCodec(
      atomic: { !DocumentSource.native.contains($0) },
      prepare: { DocumentSource.prepareNode($0, parent: $1, contentBase: contentBase()) },
      restore: DocumentSource.restoreNode
    )
  }

  public static func export(_ editor: Editor) throws -> JSONValue {
    let json = try editor.getEditorState().toJSON()
    return DocumentSource.restore(try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)))
  }
}

final class ArtideckNodesPlugin: Plugin {
  func setUp(editor: Editor) {
    CodeBlockPresentation.view = CodeCardView.self
    try? editor.registerNode(nodeType: .artideckOpaque, class: OpaqueNode.self)
    try? editor.registerNode(nodeType: .artideckImage, class: ImageNode.self)
    for kept in KeptNodes.all {
      try? editor.registerNode(nodeType: kept.getType(), class: kept)
    }
  }

  func tearDown() {}
}
