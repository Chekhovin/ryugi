import ArtideckKit
import UIKit

final class BoardPageCell: UICollectionViewCell {
  static let identifier = "board-page"
  let header = UILabel()
  let card = UIView()
  let play = UIButton(type: .system)
  var board: String?
  var onPlay: (() -> Void)?
  private var boardSize = CGSize.zero
  private var bottom: CGFloat = 0

  override init(frame: CGRect) {
    super.init(frame: frame)
    header.font = .scaled(15, .semibold)
    header.adjustsFontForContentSizeCategory = true
    header.textColor = Palette.text
    card.backgroundColor = Palette.background
    card.layer.cornerRadius = 12
    card.layer.cornerCurve = .continuous
    card.layer.shadowColor = UIColor.black.cgColor
    card.layer.shadowOpacity = 0.08
    card.layer.shadowRadius = 12
    card.layer.shadowOffset = CGSize(width: 0, height: 4)
    play.isHidden = true
    play.addAction(UIAction { [weak self] _ in self?.onPlay?() }, for: .primaryActionTriggered)
    contentView.addSubview(header)
    contentView.addSubview(play)
    contentView.addSubview(card)
  }

  required init?(coder: NSCoder) { nil }

  override func prepareForReuse() {
    super.prepareForReuse()
    showPlay(nil)
  }

  func showPlay(_ playing: Bool?) {
    play.isHidden = playing == nil
    if playing == nil { onPlay = nil }
    let on = playing == true
    play.setImage(UIImage(systemName: on ? "play.fill" : "play", withConfiguration: UIImage.SymbolConfiguration(font: .scaled(13, .semibold))), for: .normal)
    play.accessibilityTraits = on ? [.button, .selected] : .button
    play.tintColor = on ? Palette.accent : Palette.textSecondary
    play.accessibilityLabel = String(localized: on ? "artboard.board.stop" : "artboard.board.play")
    play.accessibilityIdentifier = board.map { "artboard.play.\($0)" }
    setNeedsLayout()
  }

  func content() -> UIView? { card.subviews.first }

  func place(_ view: UIView) {
    for old in card.subviews where old !== view { old.removeFromSuperview() }
    if view.superview !== card { card.addSubview(view) }
    view.layer.cornerRadius = 12
    view.layer.cornerCurve = .continuous
    view.clipsToBounds = true
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    place()
  }

  func layout(boardSize: CGSize, bottom: CGFloat) {
    self.boardSize = boardSize
    self.bottom = bottom
    place()
  }

  private func place() {
    let inset: CGFloat = 16
    let button: CGFloat = play.isHidden ? 0 : 32
    header.frame = CGRect(x: inset, y: 8, width: bounds.width - inset * 2 - button, height: 24)
    play.frame = CGRect(x: bounds.width - inset - 32, y: 4, width: 32, height: 32)
    let width = bounds.width - inset * 2
    let available = max(0, bounds.height - 44 - bottom)
    let scaled = boardSize.width > 0 ? boardSize.height * width / boardSize.width : available
    card.frame = CGRect(x: inset, y: 40, width: width, height: min(available, scaled))
    card.layer.shadowPath = UIBezierPath(roundedRect: card.bounds, cornerRadius: 12).cgPath
    card.subviews.first?.frame = card.bounds
  }
}

final class PagerView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
  private(set) var pages: [PagerPage] = []
  private(set) var index = 0
  var bottomInset: CGFloat = 0 { didSet { collection.collectionViewLayout.invalidateLayout() } }
  var onPage: ((Int) -> Void)?
  var configure: ((BoardPageCell, PagerPage) -> Void)?
  var boardSize: ((String) -> CGSize)?
  private let collection: UICollectionView

  override init(frame: CGRect) {
    let layout = UICollectionViewFlowLayout()
    layout.scrollDirection = .horizontal
    layout.minimumLineSpacing = 0
    layout.minimumInteritemSpacing = 0
    collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
    super.init(frame: frame)
    collection.isPagingEnabled = true
    collection.isPrefetchingEnabled = false
    collection.showsHorizontalScrollIndicator = false
    collection.backgroundColor = .clear
    collection.contentInsetAdjustmentBehavior = .never
    collection.register(BoardPageCell.self, forCellWithReuseIdentifier: BoardPageCell.identifier)
    collection.dataSource = self
    collection.delegate = self
    collection.accessibilityIdentifier = "artboard.pager"
    addSubview(collection)
  }

  required init?(coder: NSCoder) { nil }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard collection.frame != bounds else { return }
    collection.frame = bounds
    (collection.collectionViewLayout as? UICollectionViewFlowLayout)?.itemSize = bounds.size
    collection.collectionViewLayout.invalidateLayout()
    collection.layoutIfNeeded()
    collection.contentOffset = CGPoint(x: CGFloat(index) * bounds.width, y: 0)
  }

  func cell(for board: String) -> BoardPageCell? {
    collection.visibleCells.compactMap { $0 as? BoardPageCell }.first { $0.board == board }
  }

  var visibleBoards: Set<String> {
    Set([index - 1, index, index + 1].compactMap { pages.indices.contains($0) ? pages[$0].board : nil })
  }

  func reload(_ pages: [PagerPage], at index: Int) {
    self.pages = pages
    self.index = max(0, min(index, pages.count - 1))
    collection.setContentOffset(.zero, animated: false)
    collection.reloadData()
    collection.layoutIfNeeded()
    collection.setContentOffset(CGPoint(x: CGFloat(self.index) * collection.bounds.width, y: 0), animated: false)
  }

  func scroll(to index: Int, animated: Bool) {
    guard pages.indices.contains(index) else { return }
    self.index = index
    collection.setContentOffset(CGPoint(x: CGFloat(index) * collection.bounds.width, y: 0), animated: animated)
    if !animated { onPage?(index) }
  }

  func setPaging(_ on: Bool) {
    collection.isScrollEnabled = on
  }

  func refreshVisible() {
    for case let cell as BoardPageCell in collection.visibleCells {
      guard let path = collection.indexPath(for: cell), pages.indices.contains(path.item) else { continue }
      configure?(cell, pages[path.item])
    }
  }

  func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { pages.count }

  func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
    let cell = collectionView.dequeueReusableCell(withReuseIdentifier: BoardPageCell.identifier, for: indexPath) as! BoardPageCell
    let page = pages[indexPath.item]
    configure?(cell, page)
    cell.layout(boardSize: boardSize?(page.board) ?? .zero, bottom: bottomInset)
    return cell
  }

  func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
    guard let cell = cell as? BoardPageCell, pages.indices.contains(indexPath.item) else { return }
    configure?(cell, pages[indexPath.item])
    cell.layout(boardSize: boardSize?(pages[indexPath.item].board) ?? .zero, bottom: bottomInset)
  }

  func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
  func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { settle() }

  private func settle() {
    guard collection.bounds.width > 0 else { return }
    let next = Int((collection.contentOffset.x / collection.bounds.width).rounded())
    guard pages.indices.contains(next) else { return }
    index = next
    onPage?(next)
  }
}
