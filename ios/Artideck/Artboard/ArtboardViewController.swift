import ArtideckKit
import UIKit

final class ArtboardViewController: UIViewController {
  let artifact: Artifact
  let link: ArtifactLink
  let follow: (URL, UIViewController) -> Void
  let store: ArtboardStore
  let pager = PagerView()
  let bar = QuestionBar()
  let pool = BoardWebViewPool(capacity: 3, dataStore: WebSessions.shared.dataStore)
  var declarations: [String: TweakDeclaration] = [:]
  var tweakValues: [String: [String: TweakValue]] = [:]
  var current: String?
  let pageControl = UIPageControl()
  let swipeHint = UILabel()
  private lazy var dotsY = pageControl.centerYAnchor.constraint(equalTo: view.topAnchor, constant: 0)
  private var showsProvenance = false
  var marking: MarkSession?
  var live: ArtboardLive?
  private let titleLabel = UILabel()
  private let subtitleLabel = UILabel()
  private var media: [String: MediaBoardView] = [:]
  var player: FlowPlayerViewController?
  var prefersPager = false
  private var playing: Set<String> = []

  init?(artifact: Artifact, link: ArtifactLink, follow: @escaping (URL, UIViewController) -> Void) {
    guard let payload = artifact.payload.flatMap(ArtboardPayload.init(json:)), let base = artifact.contentBase?.absoluteString else { return nil }
    self.artifact = artifact
    self.link = link
    self.follow = follow
    let contentBase = base.hasSuffix("/") ? base : base + "/"
    let targetPage = link.target["board"].flatMap { payload.canvas.boards[$0]?.page } ?? link.target["page"].flatMap { page in payload.canvas.pages.contains { $0.id == page } ? page : nil }
    store = ArtboardStore(link: link, payload: payload, contentBase: contentBase, client: AppSession.shared.client, page: targetPage ?? ArtboardStore.firstPage(payload), otherTitle: String(localized: "artboard.other"))
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = Palette.surface
    navigationItem.largeTitleDisplayMode = .never
    setUpTitle()
    pager.translatesAutoresizingMaskIntoConstraints = false
    bar.translatesAutoresizingMaskIntoConstraints = false
    pageControl.translatesAutoresizingMaskIntoConstraints = false
    pageControl.hidesForSinglePage = true
    pageControl.isUserInteractionEnabled = false
    pageControl.currentPageIndicatorTintColor = Palette.text
    pageControl.pageIndicatorTintColor = Palette.textTertiary
    swipeHint.translatesAutoresizingMaskIntoConstraints = false
    swipeHint.font = .scaled(12)
    swipeHint.adjustsFontForContentSizeCategory = true
    swipeHint.maximumContentSizeCategory = TypeRange.chrome
    swipeHint.textColor = Palette.textTertiary
    swipeHint.text = String(localized: "artboard.swipeHint")
    swipeHint.numberOfLines = 2
    swipeHint.textAlignment = .center
    swipeHint.lineBreakMode = .byTruncatingMiddle
    view.addSubview(pager)
    view.addSubview(pageControl)
    view.addSubview(swipeHint)
    view.addSubview(bar)
    NSLayoutConstraint.activate([
      pager.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      pager.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      pager.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      pager.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
      bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
      bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      pageControl.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      dotsY,
      swipeHint.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      swipeHint.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
      swipeHint.centerYAnchor.constraint(equalTo: pageControl.centerYAnchor, constant: 22),
    ])
    pager.boardSize = { [weak self] id in
      guard let rect = self?.store.payload.canvas.boards[id]?.rect else { return .zero }
      return CGSize(width: rect.w, height: rect.h)
    }
    pager.configure = { [weak self] cell, page in self?.configure(cell, page) }
    pager.onPage = { [weak self] index in self?.landed(on: index) }
    bar.onAction = { [weak self] in self?.act() }
    bar.onReject = { [weak self] in self?.reject() }
    bar.onQuestions = { [weak self] in self?.showQuestions() }
    bar.onComments = { [weak self] in self?.showComments(nil) }
    bar.onMark = { [weak self] in self?.startMarking() }
    bar.onTweaks = { [weak self] in self?.showTweaks() }
    bar.onOverview = { [weak self] in self?.showCanvas() }
    store.onChange = { [weak self] in self?.refresh() }
    current = link.target["board"]
    rebuild(focus: link.target["group"] ?? store.payload.canvas.focus)
    startLive()
    Task { await store.load() }
  }

  override var prefersStatusBarHidden: Bool { player != nil }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    if player != nil { showPlayerChrome(true) }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    if player != nil, isMovingFromParent || isBeingDismissed { showPlayerChrome(false) }
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isMovingFromParent || isBeingDismissed || navigationController?.isBeingDismissed == true { live?.stop() }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    let covered = view.bounds.height - bar.frame.minY + 24
    if abs(pager.bottomInset - covered) > 1 { pager.bottomInset = covered }
    placeDots()
  }

  func placeDots() {
    guard let current, let card = pager.cell(for: current)?.card, card.bounds.height > 0 else { return }
    let below = card.convert(card.bounds, to: view).maxY + 20
    let room = bar.frame.minY - (showsProvenance ? 64 : 48)
    dotsY.constant = min(below, bar.frame.minY - 16)
    swipeHint.isHidden = below > room || (pageControl.numberOfPages < 2 && !showsProvenance) || marking != nil
  }

  private func setUpTitle() {
    titleLabel.font = .scaled(15, .semibold)
    titleLabel.adjustsFontForContentSizeCategory = true
    titleLabel.textColor = Palette.text
    titleLabel.text = store.payload.canvas.title ?? artifact.title
    subtitleLabel.font = .scaled(12)
    subtitleLabel.adjustsFontForContentSizeCategory = true
    subtitleLabel.textColor = Palette.textSecondary
    let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
    stack.axis = .vertical
    stack.alignment = .center
    stack.maximumContentSizeCategory = TypeRange.chrome
    navigationItem.titleView = stack
  }

  func moreMenu() -> UIMenu {
    var children: [UIMenuElement] = [UIAction(title: String(localized: "artifact.share"), image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in self?.share() }]
    let pages = store.payload.canvas.pages
    if pages.count > 1 {
      children.append(UIMenu(title: String(localized: "artboard.pages"), image: UIImage(systemName: "rectangle.stack"), children: pages.map { page in
        UIAction(title: page.name.isEmpty ? page.id : page.name, state: page.id == store.page ? .on : .off) { [weak self] _ in self?.switchPage(page.id) }
      }))
    }
    if player == nil, flowHere != nil {
      children.insert(UIAction(title: String(localized: "artboard.flow.play"), image: UIImage(systemName: "play")) { [weak self] _ in self?.playFlow(at: self?.current) }.identified("artboard.flow.play"), at: 0)
    }
    children.append(ArtifactMenu.make(link: link))
    return UIMenu(children: children)
  }

  func switchPage(_ page: String) {
    guard page != store.page else { return }
    dropPlayer()
    prefersPager = false
    playing = []
    store.show(page: page)
    rebuild(focus: nil)
    navigationItem.rightBarButtonItems?.first?.menu = moreMenu()
  }

  func rebuild(focus: String?) {
    let start = current.flatMap { store.model.round(containing: $0) != nil ? $0 : nil } ?? store.model.startBoard(focus: focus)
    guard let start else {
      pager.reload([], at: 0)
      refresh()
      return
    }
    let pages = store.model.pages(around: start)
    current = start
    pager.reload(pages, at: pages.firstIndex { $0.board == start } ?? 0)
    refresh()
    if player == nil, !prefersPager { playFlow() }
  }

  func go(to board: String) {
    if store.model.round(containing: board)?.id != current.flatMap({ store.model.round(containing: $0)?.id }) {
      current = board
      rebuild(focus: nil)
      return
    }
    guard let index = pager.pages.firstIndex(where: { $0.board == board }) else { return }
    current = board
    pager.scroll(to: index, animated: true)
    refresh()
  }

  private func landed(on index: Int) {
    guard pager.pages.indices.contains(index) else { return }
    current = pager.pages[index].board
    refresh()
    Task { await store.renewIfExpiring() }
  }

  func refresh() {
    if let player {
      bar.isHidden = true
      player.storeChanged()
      return
    }
    guard let current else {
      bar.isHidden = true
      subtitleLabel.text = nil
      return
    }
    bar.isHidden = marking != nil
    let state = store.model.bar(at: current)
    showsProvenance = state.provenance?.from != nil
    if case .verdict = state.action {
      swipeHint.text = state.provenance?.from.map { String(localized: "artboard.from \($0)") } ?? String(localized: "artboard.swipeHint.verify")
    } else {
      swipeHint.text = String(localized: "artboard.swipeHint")
    }
    bar.show(state, comments: store.openComments, tweaks: declarations[current]?.schema != nil, canAct: store.canAct, canUndo: store.canRemove)
    pageControl.numberOfPages = state.options
    pageControl.currentPage = state.option - 1
    placeDots()
    DispatchQueue.main.async { [weak self] in self?.placeDots() }
    if let round = store.model.round(containing: current) {
      subtitleLabel.text = String(localized: "artboard.subtitle \(round.title) \(round.questions.count)")
    }
    pager.refreshVisible()
  }

  private func configure(_ cell: BoardPageCell, _ page: PagerPage) {
    guard player == nil, let spec = store.payload.canvas.boards[page.board] else { return }
    let header = NSMutableAttributedString(string: store.model.header(of: page, title: spec.title ?? page.board))
    if store.model.payload.canvas.groups[page.question]?.recommend.contains(page.board) == true {
      header.append(NSAttributedString(string: "  " + String(localized: "artboard.recommended"), attributes: [
        .font: UIFont.scaled(12, .medium), .foregroundColor: Palette.accent,
      ]))
    }
    if store.model.bar(at: page.board).chosen {
      let mark = NSTextAttachment(image: UIImage(systemName: "checkmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(font: .scaled(12, .semibold)))!.withTintColor(Palette.text, renderingMode: .alwaysOriginal))
      header.append(NSAttributedString(string: "  "))
      header.append(NSAttributedString(attachment: mark))
      header.append(NSAttributedString(string: " " + String(localized: "artboard.chosen"), attributes: [.font: UIFont.scaled(12, .semibold), .foregroundColor: Palette.text]))
    }
    cell.header.attributedText = header
    cell.board = page.board
    cell.showPlay(spec.interactive && !spec.isMedia ? playing.contains(page.board) : nil)
    cell.onPlay = { [weak self] in self?.togglePlaying(page.board) }
    cell.accessibilityIdentifier = "artboard.page.\(page.board)"
    let version = store.payload.versions[spec.file] ?? 0
    guard let url = BoardSource.url(contentBase: store.contentBase, board: spec, version: version, runtimeVersion: store.payload.runtimeVersion) else { return }
    if spec.isMedia {
      let view = media[page.board] ?? MediaBoardView()
      media[page.board] = view
      view.show(spec, url: url)
      view.onZoom = { [weak self] zoomed in self?.pager.setPaging(!zoomed && self?.marking == nil) }
      cell.place(view)
      return
    }
    let web = pool.view(for: page.board, keeping: pager.visibleBoards)
    web.show(boardId: page.board, board: spec, url: url, runtimeVersion: store.payload.runtimeVersion)
    web.onEvent = { [weak self] event in self?.received(event, from: page.board) }
    web.onZoom = { [weak self] zoomed in self?.pager.setPaging(!zoomed && self?.marking == nil) }
    web.onPin = { [weak self] thread in self?.showComments(.thread(thread)) }
    web.setInteractive(playing.contains(page.board))
    web.showPins(pins(on: page.board))
    cell.place(web)
  }

  private func togglePlaying(_ board: String) {
    if playing.remove(board) == nil { playing.insert(board) }
    pager.refreshVisible()
  }

  func received(_ event: BoardWebEvent, from board: String) {
    switch event {
    case .tweaks(let declaration):
      adopt(declaration, for: board)
      if board == current { refresh() }
    case .failed:
      Task { await store.renewIfExpiring() }
    default:
      break
    }
  }

  private func act() {
    guard let current else { return }
    switch store.model.bar(at: current).action {
    case .choose, .chosen:
      guard let pick = store.model.choose(current) else { return }
      Task {
        guard await store.send(pick.op) else { return failed() }
        if let advance = pick.advance { go(to: advance) }
      }
    case .submit:
      guard let op = store.model.submit(at: current) else { return }
      Task { if await !store.send(op) { failed() } }
    case .submitted:
      guard let op = store.model.withdraw(at: current) else { return }
      Task { if await !store.send(op) { failed() } }
    case .verdict(.pass):
      guard store.canRemove, let op = store.model.undoPass(at: current) else { return }
      Task { if await !store.send(op) { failed() } }
    case .verdict:
      guard let op = store.model.verdict(.pass, at: current, text: "") else { return }
      Task { if await !store.send(op) { failed() } }
    default:
      break
    }
  }

  private func reject() {
    guard let current else { return }
    let alert = UIAlertController(title: String(localized: "artboard.reject.title"), message: nil, preferredStyle: .alert)
    let send = UIAlertAction(title: String(localized: "artboard.reject"), style: .destructive) { [weak self, weak alert] _ in
      let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      guard let self, !text.isEmpty, let op = self.store.model.verdict(.reject, at: current, text: text) else { return }
      Task { if await !self.store.send(op) { self.failed() } }
    }
    send.isEnabled = false
    alert.addTextField { [weak send] field in
      field.placeholder = String(localized: "artboard.reject.placeholder")
      field.accessibilityIdentifier = "artboard.reject.reason"
      field.addAction(UIAction { [weak send, weak field] _ in
        send?.isEnabled = !(field?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      }, for: .editingChanged)
    }
    alert.addAction(UIAlertAction(title: String(localized: "artboard.cancel"), style: .cancel))
    alert.addAction(send)
    present(alert, animated: true)
  }

  func failed() {
    let alert = UIAlertController(title: String(localized: "artboard.sendFailed"), message: nil, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    present(alert, animated: true)
  }

  func showQuestions() {
    QuestionListSheet.present(from: self, store: store, current: current) { [weak self] board in self?.go(to: board) }
  }

  func showComments(_ target: BoardCommentsSheet.Target?) {
    let sheet = BoardCommentsSheet(store: store, target: target) { [weak self] board in self?.pick(board) }
    BoardCommentsSheet.present(sheet, from: self)
  }

  private func share() {
    let sheet = UIActivityViewController(activityItems: [link.webURL], applicationActivities: nil)
    sheet.popoverPresentationController?.sourceItem = navigationItem.rightBarButtonItems?.first
    present(sheet, animated: true)
  }
}
