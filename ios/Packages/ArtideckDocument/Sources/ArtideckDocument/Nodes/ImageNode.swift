import ArtideckKit
import CryptoKit
import Foundation
import Lexical
import UIKit

extension NodeType {
  static let artideckImage = NodeType(rawValue: "image")
}

public final class ImageNode: DecoratorNode {
  static let resolvedKey = "artideckSource"

  private(set) var fields: [String: JSONValue] = [:]
  public private(set) var source: URL?

  public required init(_ key: NodeKey?) {
    super.init(key)
  }

  convenience init(fields: [String: JSONValue], source: URL?, key: NodeKey?) {
    self.init(key)
    self.fields = fields
    self.source = source
  }

  public required init(from decoder: Decoder) throws {
    var fields = try NodeFields.decode(from: decoder)
    try super.init(from: decoder)
    source = fields.removeValue(forKey: Self.resolvedKey)?.string.flatMap(URL.init(string:))
    self.fields = fields
  }

  override public func encode(to encoder: Encoder) throws {
    try super.encode(to: encoder)
    try NodeFields.encode(fields, to: encoder)
  }

  override public class func getType() -> NodeType { .artideckImage }

  override public func clone() -> Self {
    Self(fields: fields, source: source, key: key)
  }

  public var src: String { fields["src"]?.string ?? "" }
  public var altText: String { fields["altText"]?.string ?? "" }

  public var aspect: CGFloat {
    guard let width = fields["width"]?.number, let height = fields["height"]?.number, width > 0, height > 0 else { return 9 / 16 }
    return height / width
  }

  public var caption: String { fields["caption"]?.string ?? "" }

  override public func createView() -> UIView {
    MainActor.assumeIsolated { ImageBlockView() }
  }

  override public func decorate(view: UIView) {
    let label = altText
    let caption = caption
    let aspect = aspect
    let source = source
    let hash = fields["thumbhash"]?.string
    MainActor.assumeIsolated {
      guard let view = view as? ImageBlockView else { return }
      view.show(caption: caption, label: label, aspect: aspect, hash: hash)
      guard let source else { return }
      ImageLoader.shared.load(source) { [weak view] image in view?.reveal(image) }
    }
  }

  override public func sizeForDecoratorView(textViewWidth: CGFloat, attributes: [NSAttributedString.Key: Any]) -> CGSize {
    let width = min(textViewWidth, CGFloat(fields["displayWidth"]?.number ?? fields["width"]?.number ?? Double(textViewWidth)))
    let caption = caption
    let aspect = aspect
    let height = MainActor.assumeIsolated { ImageBlockView.height(width: width, aspect: aspect, caption: caption) }
    return CGSize(width: width, height: ceil(height))
  }
}

@MainActor
final class ImageBlockView: UIView {
  private static let margin: CGFloat = 12
  private static let captionGap: CGFloat = 8
  let image = UIImageView()
  private let blur = UIImageView()
  private let caption = KeptViews.label()
  private var aspect: CGFloat = 9 / 16
  private var shownHash: String?

  override init(frame: CGRect) {
    super.init(frame: frame)
    image.contentMode = .scaleAspectFill
    image.clipsToBounds = true
    image.layer.cornerRadius = KeptViews.cardRadius
    image.layer.cornerCurve = .continuous
    blur.contentMode = .scaleAspectFill
    blur.clipsToBounds = true
    blur.layer.cornerRadius = KeptViews.cardRadius
    blur.layer.cornerCurve = .continuous
    blur.backgroundColor = DocumentPalette.surface
    image.isAccessibilityElement = true
    image.accessibilityTraits = .image
    addSubview(blur)
    addSubview(image)
    addSubview(caption)
  }

  required init?(coder: NSCoder) { nil }

  private static func captionText(_ text: String) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    return NSAttributedString(string: text, attributes: [
      .font: UIFont.scaled(13), .foregroundColor: DocumentPalette.textSecondary, .paragraphStyle: paragraph,
    ])
  }

  static func height(width: CGFloat, aspect: CGFloat, caption: String) -> CGFloat {
    let text = caption.isEmpty ? 0 : captionGap + KeptViews.textHeight(captionText(caption), width: width)
    return margin * 2 + ceil(width * aspect) + text
  }

  func show(caption text: String, label: String, aspect: CGFloat, hash: String?) {
    self.aspect = aspect
    if hash != shownHash {
      shownHash = hash
      blur.image = hash.flatMap(ThumbHash.image)
    }
    image.accessibilityLabel = label
    caption.attributedText = text.isEmpty ? nil : Self.captionText(text)
    caption.isHidden = text.isEmpty
    setNeedsLayout()
  }

  func reveal(_ loaded: UIImage?) {
    let fades = image.image == nil && window != nil && loaded != nil
    image.image = loaded
    guard fades else { return }
    image.alpha = 0
    UIView.animate(withDuration: 0.25) { self.image.alpha = 1 }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let imageHeight = ceil(bounds.width * aspect)
    image.frame = CGRect(x: 0, y: Self.margin, width: bounds.width, height: imageHeight)
    blur.frame = image.frame
    let text = caption.attributedText ?? NSAttributedString()
    caption.frame = CGRect(x: 0, y: image.frame.maxY + Self.captionGap, width: bounds.width, height: KeptViews.textHeight(text, width: bounds.width))
  }
}

@MainActor
final class ImageLoader {
  static let shared = ImageLoader()
  private let cache = NSCache<NSURL, UIImage>()
  private let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "artideck/images")

  func load(_ url: URL, completion: @escaping (UIImage?) -> Void) {
    if let cached = cache.object(forKey: url as NSURL) {
      completion(cached)
      return
    }
    let file = ContentAddress.stableKey(for: url).flatMap { key in
      folder?.appending(path: SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined())
    }
    Task {
      let saved = await Self.read(file)
      var data = saved
      if data == nil { data = try? await URLSession.shared.data(from: url).0 }
      let decoded = data.flatMap(UIImage.init(data:))
      if let decoded {
        cache.setObject(decoded, forKey: url as NSURL)
        if saved == nil, let data, let file { Self.write(data, to: file) }
      }
      completion(decoded)
    }
  }

  nonisolated private static func read(_ file: URL?) async -> Data? {
    guard let file else { return nil }
    return await Task.detached { try? Data(contentsOf: file) }.value
  }

  nonisolated private static func write(_ data: Data, to file: URL) {
    Task.detached(priority: .utility) {
      try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? data.write(to: file, options: .atomic)
    }
  }
}
