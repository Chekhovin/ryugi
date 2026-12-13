import ArtideckKit
import Lexical
import UIKit

public struct OutlineItem: Hashable, Sendable {
  public let level: Int
  public let title: String
}

@MainActor
public final class DocumentView: UIView {
  public let lexicalView: LexicalView
  public var editor: Editor { lexicalView.editor }
  private var header: UIView?
  private var blocks: BlockState!
  private var removeContentListener: (() -> Void)?
  private var lock: EditLock?
  private var beganEditing: NSObjectProtocol?
  let commentMenu = CommentMenu()
  var commentAnchors: [DocumentAnchor] = []
  let commentLayer = CALayer()
  private var markedWidth: CGFloat = 0
  private var removeMarkListener: (() -> Void)?
  public private(set) lazy var formatBar = FormatBar(editor: editor)
  public var onBeginEditing: (() -> Void)?

  public var isEditable: Bool { lexicalView.textView.isEditable }

  public var blockPage: BlockPage? {
    get { blocks.page }
    set { blocks.page = newValue }
  }

  public var onOpenURL: ((URL) -> Void)? {
    get { blocks.openURL }
    set { blocks.openURL = newValue }
  }

  public override init(frame: CGRect) {
    lexicalView = LexicalView(editorConfig: DocumentEditor.config(), featureFlags: FeatureFlags())
    super.init(frame: frame)
    blocks = BlockState(editor: lexicalView.editor)
    lexicalView.textView.isEditable = false
    lexicalView.textView.backgroundColor = .clear
    lexicalView.textView.textContainerInset = UIEdgeInsets(top: 0, left: 20, bottom: 140, right: 20)
    lexicalView.textView.alwaysBounceVertical = true
    followTextSize()
    lexicalView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(lexicalView)
    removeMarkListener = lexicalView.editor.registerUpdateListener { [weak self] _, _, _ in
      DispatchQueue.main.async { self?.markComments() }
    }
    NSLayoutConstraint.activate([
      lexicalView.topAnchor.constraint(equalTo: topAnchor),
      lexicalView.bottomAnchor.constraint(equalTo: bottomAnchor),
      lexicalView.leadingAnchor.constraint(equalTo: leadingAnchor),
      lexicalView.trailingAnchor.constraint(equalTo: trailingAnchor),
    ])
  }

  required init?(coder: NSCoder) { nil }

  private func followTextSize() {
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
      let editor = self.lexicalView.editor
      DocumentTheme.apply(to: editor.getTheme(), in: self.traitCollection)
      try? editor.setEditorState(editor.getEditorState())
    }
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in self.markComments() }
  }

  public var scrollView: UIScrollView { lexicalView.textView }

  public func load(_ state: JSONValue, contentBase: URL?) throws {
    try DocumentEditor.load(state, contentBase: contentBase, into: editor)
  }

  public func setEditable(_ editable: Bool) {
    let textView = lexicalView.textView
    guard editable != textView.isEditable else { return }
    if !editable { textView.resignFirstResponder() }
    textView.isEditable = editable
    textView.inputAccessoryView = editable ? formatBar : nil
    formatBar.onDismiss = { [weak textView] in textView?.resignFirstResponder() }
    lock?.remove()
    lock = editable ? EditLock(editor: editor) : nil
    if editable, beganEditing == nil {
      beganEditing = NotificationCenter.default.addObserver(forName: UITextView.textDidBeginEditingNotification, object: textView, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.onBeginEditing?() }
      }
    }
    blocks.editing = editable
    blocks.relayoutLocked()
  }

  public func setHeader(_ view: UIView) {
    header?.removeFromSuperview()
    header = view
    lexicalView.textView.addSubview(view)
    setNeedsLayout()
  }

  public override func layoutSubviews() {
    super.layoutSubviews()
    if bounds.width != markedWidth {
      markedWidth = bounds.width
      DispatchQueue.main.async { [weak self] in self?.markComments() }
    }
    guard let header else { return }
    let textView = lexicalView.textView
    let width = bounds.width - 40
    let height = header.systemLayoutSizeFitting(
      CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
      withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    ).height
    header.frame = CGRect(x: 20, y: 0, width: width, height: height)
    if textView.textContainerInset.top != height + 8 {
      textView.textContainerInset.top = height + 8
    }
  }

  public var onContentChange: (() -> Void)? {
    didSet {
      removeContentListener?()
      removeContentListener = onContentChange.map { change in
        editor.registerUpdateListener { _, _, _ in DispatchQueue.main.async { change() } }
      }
    }
  }

  public func asks() -> [DocumentAsk] {
    var found: [DocumentAsk] = []
    try? editor.read {
      func visit(_ node: Node, _ blockId: String) {
        if let kept = node as? KeptNode, kept.type.rawValue == "ask",
          let ask = Asks.ask(.object(kept.fields), blockId: blockId) {
          found.append(ask)
        }
        (node as? ElementNode)?.getChildren().forEach { visit($0, blockId) }
      }
      for block in getRoot()?.getChildren() ?? [] {
        visit(block, block.getStateString("blockId") ?? "")
      }
    }
    return found
  }

  public var overlayHeight: CGFloat = 0 {
    didSet {
      let textView = lexicalView.textView
      textView.contentInset.bottom = overlayHeight
      textView.verticalScrollIndicatorInsets.bottom = overlayHeight
    }
  }

  public func updateVisibleAskMenu(_ id: String, _ menu: UIMenu) {
    guard let button = AskButton.showing, button.askId == id else { return }
    button.contextMenuInteraction?.updateVisibleMenu { _ in menu }
  }

  public func showAsks(_ looks: [String: AskTagLook], presenter: AskPresenter?) {
    let state: BlockState = blocks
    guard state.asks != looks || state.askPresenter !== presenter else { return }
    state.asks = looks
    state.askPresenter = presenter
    redraw("ask")
  }

  public func refTargets() -> [String] {
    var found: [String] = []
    try? editor.read {
      func visit(_ node: Node) {
        if let kept = node as? KeptNode, kept.type.rawValue == "ref", let to = kept.fields["to"]?.string, !to.isEmpty, !found.contains(to) {
          found.append(to)
        }
        (node as? ElementNode)?.getChildren().forEach(visit)
      }
      getRoot().map(visit)
    }
    return found
  }

  public func showRefs(_ refs: [String: RefInfo]) {
    guard blocks.refs != refs else { return }
    blocks.refs = refs
    redraw("ref")
  }

  public func reloadBlocks() {
    try? editor.update {
      func visit(_ node: Node) {
        if node is KeptNode || node is OpaqueNode { _ = try? node.getWritable() }
        (node as? ElementNode)?.getChildren().forEach(visit)
      }
      getRoot().map(visit)
    }
  }

  private func redraw(_ type: String) {
    try? editor.update {
      func visit(_ node: Node) {
        if let kept = node as? KeptNode, kept.type.rawValue == type { _ = try? kept.getWritable() }
        (node as? ElementNode)?.getChildren().forEach(visit)
      }
      getRoot().map(visit)
    }
  }

  public func outline() -> [OutlineItem] {
    var items: [OutlineItem] = []
    try? editor.read {
      for case let heading as HeadingNode in getRoot()?.getChildren() ?? [] {
        let title = heading.getTextContent().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { continue }
        items.append(OutlineItem(level: DocumentOutline.level(heading.getTag()), title: title))
      }
    }
    return items
  }

  public func scroll(to item: OutlineItem) {
    let textView = lexicalView.textView
    let text = textView.textStorage.string as NSString
    let headings = outline()
    var cursor = 0
    for heading in headings {
      let found = text.range(of: heading.title, range: NSRange(location: cursor, length: text.length - cursor))
      guard found.location != NSNotFound else { continue }
      cursor = found.location + found.length
      guard heading == item else { continue }
      scroll(toOffset: found.location)
      return
    }
  }

  func scroll(toOffset offset: Int) {
    let textView = lexicalView.textView
    guard let top = fragmentTop(at: offset) else { return }
    let y = top + textView.textContainerInset.top - textView.adjustedContentInset.top - 12
    let limit = max(-textView.adjustedContentInset.top, textView.contentSize.height - textView.bounds.height + textView.adjustedContentInset.bottom)
    textView.setContentOffset(CGPoint(x: 0, y: min(max(-textView.adjustedContentInset.top, y), limit)), animated: true)
  }
}

extension DocumentView {
  // Reading textView.layoutManager would switch the text view to TextKit 1 and drop Lexical's TextKit 2 drawing (list bullets, quote bars).
  fileprivate func fragmentTop(at offset: Int) -> CGFloat? {
    let textView = lexicalView.textView
    guard
      let layout = textView.textLayoutManager,
      let content = layout.textContentManager,
      let location = content.location(content.documentRange.location, offsetBy: offset)
    else { return nil }
    layout.ensureLayout(for: NSTextRange(location: location))
    var top: CGFloat?
    layout.enumerateTextLayoutFragments(from: location, options: [.ensuresLayout]) { fragment in
      top = fragment.layoutFragmentFrame.minY
      return false
    }
    return top
  }
}

enum DocumentOutline {
  static func level(_ tag: HeadingTagType) -> Int {
    Int(tag.rawValue.dropFirst()) ?? 6
  }
}
