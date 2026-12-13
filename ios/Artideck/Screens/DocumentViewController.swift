import ArtideckDocument
import ArtideckKit
import UIKit
import WebKit

final class DocumentViewController: UIViewController {
  private var artifact: Artifact
  private let link: ArtifactLink
  private let webReady: Bool
  private let documentView = DocumentView()
  private lazy var outlineButton = UIBarButtonItem(image: UIImage(systemName: "list.bullet"), menu: nil)
  private lazy var comments = CommentsStore(link: link, mode: .document)
  private lazy var commentsButton = CommentsBarButton { [weak self] in self?.openComments(nil) }
  private let follow: (URL, UIViewController) -> Void
  private var live: DocumentLive?
  private lazy var asks = AskController(documentView: documentView, comments: comments)
  private var askedRefs: Set<String> = []
  private var foundRefs: [String: RefInfo] = [:]
  private let askBar = AskSubmitBar()

  init(artifact: Artifact, link: ArtifactLink, webReady: Bool = true, follow: @escaping (URL, UIViewController) -> Void) {
    self.artifact = artifact
    self.link = link
    self.webReady = webReady
    self.follow = follow
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { nil }

  override func loadView() {
    view = documentView
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = Palette.background
    navigationItem.title = nil
    navigationItem.largeTitleDisplayMode = .never
    if webReady { documentView.blockPage = blockPage() }
    documentView.onOpenURL = { [weak self] url in
      guard let self else { return }
      self.follow(url, self)
    }
    documentView.setHeader(DocumentHeader(symbol: "doc.text", kind: String(localized: "kind.document"), meta: ArtifactMeta.text(for: artifact)))
    live = makeLive()
    if live?.restore(unlessPublishedAfter: ArtifactMeta.date(artifact.updatedAt)) != true, let state = artifact.payload?["state"] {
      try? documentView.load(state, contentBase: artifact.contentBase)
    }
    outlineButton.preferredMenuElementOrder = .fixed
    refreshOutline()
    resolveRefs()
    startLive()
    let share = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), primaryAction: UIAction { [weak self] _ in self?.share() })
    toolbarItems = [outlineButton, .flexibleSpace(), commentsButton.item, share]
    documentView.enableComments(title: String(localized: "comments.action")) { [weak self] anchor in
      self?.openComments(.block(blockId: anchor.blockId, quote: anchor.quote))
    }
    askBar.isHidden = true
    askBar.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(askBar)
    NSLayoutConstraint.activate([
      askBar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
      askBar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
      askBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
    ])
    askBar.onSubmit = { [weak self] in self?.asks.submit() }
    askBar.onWithdraw = { [weak self] in self?.asks.withdraw() }
    askBar.onJump = { [weak self] in
      guard let self, let block = asks.firstBlank() else { return }
      documentView.scroll(toBlock: block)
    }
    askBar.onDecide = { [weak self] choice in
      guard let self, case .approval(let id) = asks.barState else { return }
      asks.decide(id, choice: choice)
    }
    asks.host = self
    asks.onComment = { [weak self] view in self?.openComments(.block(blockId: view.blockId, quote: "")) }
    asks.onChange = { [weak self] in self?.showAskBar() }
    documentView.onContentChange = { [weak self] in
      self?.asks.refresh()
      self?.resolveRefs()
    }
    Task {
      await comments.load()
      setNeedsUpdateProperties()
    }
  }

  func refresh(with fresh: Artifact) {
    let previous = artifact
    artifact = fresh
    documentView.setHeader(DocumentHeader(symbol: "doc.text", kind: String(localized: "kind.document"), meta: ArtifactMeta.text(for: fresh)))
    if documentView.blockPage != nil { documentView.blockPage = blockPage() }
    live?.contentBase = fresh.liveContentBase
    guard live?.showsLiveCopy != true, let state = fresh.payload?["state"],
      state != previous.payload?["state"] || fresh.contentBase != previous.contentBase
    else { return }
    try? documentView.load(state, contentBase: fresh.contentBase)
    refreshOutline()
  }

  func webSessionReady() {
    guard documentView.blockPage == nil else { return }
    documentView.blockPage = blockPage()
    documentView.reloadBlocks()
  }

  private func blockPage() -> BlockPage {
    BlockPage(url: Self.blockURL(for: link), artifactID: link.id, contentBase: artifact.blockContentBase, dataStore: WebSessions.shared.dataStore)
  }

  private func makeLive() -> DocumentLive? {
    guard artifact.liveContentBase != nil, let account = AppSession.shared.account else { return nil }
    return DocumentLive(
      link: link, token: account.token, account: account.login, cache: ArtifactCache.shared,
      contentBase: artifact.liveContentBase, documentView: documentView
    )
  }

  private func startLive() {
    guard let live else {
      navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: ArtifactMenu.make(link: link))
      return
    }
    let capsule = LiveCapsule(link: link, published: artifact.published)
    live.onStatus = { [weak self] status in
      capsule.show(status)
      self?.refreshOutline()
      self?.explainUnpublished(status)
    }
    live.onComments = { [weak self] page in self?.comments.received(page) }
    live.onHubComments = { [weak self, weak live] online in
      guard let self else { return }
      if online, let live {
        comments.goLive { try await live.comment($0) }
      } else {
        Task { await self.comments.leaveLive() }
      }
    }
    capsule.onReconnect = { [weak live] in live?.reconnect() }
    navigationItem.rightBarButtonItem = capsule.item
    live.start()
  }

  private func explainUnpublished(_ status: DocumentLive.Status) {
    guard artifact.payload?["state"] == nil else { return }
    switch status {
    case .offline, .refused, .readOnly:
      guard live?.showsLiveCopy != true else { return }
      var config = UIContentUnavailableConfiguration.empty()
      config.image = UIImage(systemName: "desktopcomputer")
      config.text = String(localized: "document.unpublished.title")
      config.secondaryText = status == .offline
        ? String(localized: "document.unpublished.offline")
        : String(localized: "document.unpublished.unavailable")
      var button = UIButton.Configuration.filled()
      button.title = String(localized: "access.retry")
      button.baseBackgroundColor = Palette.text
      button.baseForegroundColor = Palette.background
      button.cornerStyle = .capsule
      config.button = button
      config.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.live?.reconnect() }
      contentUnavailableConfiguration = config
    case .editing:
      contentUnavailableConfiguration = nil
    case .connecting:
      break
    }
  }

  private func resolveRefs() {
    let targets = Set(documentView.refTargets()).subtracting(askedRefs)
    guard !targets.isEmpty else { return }
    askedRefs.formUnion(targets)
    let client = AppSession.shared.client
    Task { [weak self] in
      let found = await withTaskGroup(of: (String, RefInfo?).self) { group in
        for id in targets { group.addTask { (id, try? await client.ref(id)) } }
        var found: [String: RefInfo] = [:]
        for await (id, info) in group { if let info { found[id] = info } }
        return found
      }
      guard let self else { return }
      foundRefs.merge(found) { $1 }
      documentView.showRefs(foundRefs)
    }
  }

  private func refreshOutline() {
    outlineButton.menu = outlineMenu()
    outlineButton.isEnabled = !documentView.outline().isEmpty
  }

  override func updateProperties() {
    super.updateProperties()
    commentsButton.show(count: comments.openCount)
    documentView.showComments((comments.page?.comments ?? []).compactMap { thread in
      guard !thread.resolved, let blockId = thread.blockId else { return nil }
      return DocumentAnchor(blockId: blockId, quote: thread.quote)
    })
    asks.refresh()
  }

  private func showAskBar() {
    let state = asks.barState
    if let state { askBar.show(state, busy: asks.busy, failed: asks.barFailed) }
    let hidden = state == nil
    documentView.overlayHeight = hidden ? 0 : askBar.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height + 12
    guard askBar.isHidden != hidden else { return }
    if !hidden {
      askBar.isHidden = false
      askBar.alpha = 0
      askBar.transform = CGAffineTransform(translationX: 0, y: 16)
    }
    UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
      self.askBar.alpha = hidden ? 0 : 1
      self.askBar.transform = hidden ? CGAffineTransform(translationX: 0, y: 16) : .identity
    } completion: { _ in
      if hidden { self.askBar.isHidden = true }
    }
  }

  private func openComments(_ target: CommentsSheet.Target?) {
    let sheet = CommentsSheet(store: comments, target: target, summary: { [weak self] thread in
      self?.summary(of: thread) ?? ""
    }, onShowBlock: { [weak self] thread in
      guard let id = thread.blockId else { return }
      self?.documentView.scroll(toBlock: id)
    })
    CommentsSheet.present(sheet, from: self)
  }

  private func summary(of thread: CommentThread) -> String {
    if let ask = thread.ask { return String(localized: "comments.answer \(ask)") }
    if !thread.quote.isEmpty { return thread.quote }
    let text = thread.blockId.flatMap(documentView.blockText) ?? ""
    return text.isEmpty ? String(localized: "comments.wholeBlock") : String(text.prefix(80))
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    navigationController?.setToolbarHidden(false, animated: animated)
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    navigationController?.setToolbarHidden(true, animated: animated)
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isMovingFromParent || isBeingDismissed || navigationController?.isBeingDismissed == true { live?.stop() }
  }

  private static func blockURL(for link: ArtifactLink) -> URL {
    #if DEBUG
    if let override = ProcessInfo.processInfo.environment["ARTIDECK_BLOCK_URL"].flatMap(URL.init(string:)) { return override }
    #endif
    return Cloud.origin.appending(path: "a/\(link.id)/block")
  }

  private func outlineMenu() -> UIMenu {
    var items = documentView.outline()
    if items.filter({ $0.level == 1 }).count == 1, items.first?.level == 1 { items.removeFirst() }
    let top = items.map(\.level).min() ?? 1
    var sections: [[OutlineItem]] = []
    for item in items {
      if item.level == top || sections.isEmpty { sections.append([item]) } else { sections[sections.count - 1].append(item) }
    }
    return UIMenu(title: String(localized: "document.outline"), children: sections.map { section in
      UIMenu(options: .displayInline, children: section.map { item in
        UIAction(title: item.title) { [weak self] _ in self?.documentView.scroll(to: item) }
      })
    })
  }

  private func share() {
    let sheet = UIActivityViewController(activityItems: [link.webURL], applicationActivities: nil)
    sheet.popoverPresentationController?.sourceItem = toolbarItems?.last
    present(sheet, animated: true)
  }
}

final class DocumentHeader: UIView {
  init(symbol: String, kind: String, meta: String) {
    super.init(frame: .zero)
    let icon = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)))
    icon.tintColor = Palette.textSecondary
    let kindLabel = UILabel()
    kindLabel.text = kind
    kindLabel.font = .scaled(13)
    kindLabel.adjustsFontForContentSizeCategory = true
    kindLabel.textColor = Palette.textSecondary
    let metaLabel = UILabel()
    metaLabel.text = meta
    metaLabel.font = .scaled(13)
    metaLabel.adjustsFontForContentSizeCategory = true
    metaLabel.textColor = Palette.textTertiary
    metaLabel.accessibilityIdentifier = "document.meta"
    let row = UIStackView(arrangedSubviews: [icon, kindLabel, metaLabel])
    row.spacing = 6
    row.alignment = .center
    row.setCustomSpacing(10, after: kindLabel)
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)
    NSLayoutConstraint.activate([
      row.topAnchor.constraint(equalTo: topAnchor, constant: 8),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
    ])
  }

  required init?(coder: NSCoder) { nil }
}

enum ArtifactMeta {
  static func text(for artifact: Artifact) -> String {
    var parts: [String] = []
    if let version = artifact.version { parts.append("v\(version)") }
    if let date = date(artifact.updatedAt) {
      parts.append(RelativeDateTimeFormatter().localizedString(for: date, relativeTo: .now))
    }
    return parts.joined(separator: " · ")
  }

  static func date(_ text: String) -> Date? {
    (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
  }
}
@MainActor
enum ArtifactMenu {
  static func make(link: ArtifactLink) -> UIMenu {
    UIMenu(options: .displayInline, children: [
      UIAction(title: String(localized: "access.openInSafari"), image: UIImage(systemName: "safari")) { _ in
        UIApplication.shared.open(link.webURL)
      },
      UIAction(title: String(localized: "artifact.copyLink"), image: UIImage(systemName: "link")) { _ in
        UIPasteboard.general.url = link.webURL
      },
    ])
  }
}
