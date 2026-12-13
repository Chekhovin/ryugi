import ArtideckKit
import UIKit
import WebKit

enum BoardWebEvent {
  case loaded
  case ready
  case failed(String)
  case interacted
  case changed
  case tweaks(TweakDeclaration)
  case hotspots(Set<String>)
  case hotspot(String)
  case miss([HotspotRect])
}

struct HotspotRect: Equatable {
  var edge: String
  var rect: CGRect
}

private final class WeakMessages: NSObject, WKScriptMessageHandler {
  weak var target: BoardWebView?

  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    target?.received(message.body)
  }
}

final class BoardWebView: UIView, WKNavigationDelegate {
  var onEvent: ((BoardWebEvent) -> Void)?
  var onZoom: ((Bool) -> Void)?
  private(set) var boardId: String?
  private(set) var address: URL?

  let webView: WKWebView
  private let messages = WeakMessages()
  private var hostReady = false
  private var queued: (() -> Void)?
  private var loaded: [String: Any]?
  private var interactive = false
  private var runtimeVersion: String?
  private var connection: String?
  private var session: String?
  private var boardSize = CGSize(width: 1, height: 1)
  private var playing: Set<String>?
  private var pinViews: [(view: UIButton, x: Double, y: Double)] = []
  var onPin: ((String) -> Void)?

  init(dataStore: WKWebsiteDataStore) {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = dataStore
    configuration.allowsInlineMediaPlayback = true
    configuration.mediaTypesRequiringUserActionForPlayback = []
    configuration.setURLSchemeHandler(BoardHostScheme(), forURLScheme: BoardHostPage.scheme)
    configuration.userContentController.add(messages, name: "board")
    webView = WKWebView(frame: .zero, configuration: configuration)
    super.init(frame: .zero)
    messages.target = self
    webView.isOpaque = false
    webView.backgroundColor = .clear
    webView.scrollView.backgroundColor = .clear
    webView.scrollView.contentInsetAdjustmentBehavior = .never
    webView.navigationDelegate = self
    webView.frame = bounds
    webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(webView)
    webView.scrollView.pinchGestureRecognizer?.addTarget(self, action: #selector(pinched))
    webView.load(URLRequest(url: BoardHostPage.url))
  }

  var zoomable: Bool {
    get { webView.scrollView.pinchGestureRecognizer?.isEnabled ?? false }
    set { webView.scrollView.pinchGestureRecognizer?.isEnabled = newValue }
  }

  @objc private func pinched() {
    let scroll = webView.scrollView
    onZoom?(scroll.zoomScale > scroll.minimumZoomScale + 0.01)
    placePins()
  }

  func showPins(_ pins: [(thread: String, number: Int, x: Double, y: Double)]) {
    pinViews.forEach { $0.view.removeFromSuperview() }
    pinViews = pins.map { pin in
      var config = UIButton.Configuration.filled()
      config.baseBackgroundColor = Palette.accent
      config.cornerStyle = .capsule
      config.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6)
      config.attributedTitle = AttributedString("\(pin.number)", attributes: AttributeContainer([.font: UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold)]))
      let button = UIButton(configuration: config)
      button.accessibilityIdentifier = "artboard.pin.\(pin.number)"
      button.addAction(UIAction { [weak self] _ in self?.onPin?(pin.thread) }, for: .primaryActionTriggered)
      webView.scrollView.addSubview(button)
      return (button, pin.x, pin.y)
    }
    placePins()
  }

  private func placePins() {
    guard boardSize.width > 0 else { return }
    let scale = webView.bounds.width / boardSize.width * webView.scrollView.zoomScale
    for pin in pinViews {
      pin.view.sizeToFit()
      pin.view.bounds.size = CGSize(width: max(24, pin.view.bounds.width), height: 24)
      pin.view.center = CGPoint(x: pin.x * scale, y: pin.y * scale)
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    placePins()
  }

  required init?(coder: NSCoder) { nil }

  func show(boardId: String, board: BoardSpec, url: URL, runtimeVersion: String?) {
    guard address != url || self.boardId != boardId else { return }
    self.boardId = boardId
    address = url
    self.runtimeVersion = runtimeVersion
    boardSize = CGSize(width: board.rect.w, height: board.rect.h)
    connection = nil
    session = nil
    let spec: [String: Any] = [
      "src": url.absoluteString,
      "sandbox": BoardHostPage.sameSiteSandbox,
      "w": board.rect.w,
      "h": board.rect.h,
      "interactive": board.interactive,
    ]
    loaded = spec
    perform { [weak self] in self?.load() }
  }

  private func load() {
    guard var spec = loaded else { return }
    spec["live"] = interactive
    call("__board.load", spec)
  }

  func setInteractive(_ on: Bool) {
    guard on != interactive else { return }
    interactive = on
    if hostReady { call("__board.interactive", on) }
  }

  func play(edges: Set<String>) {
    playing = edges
    if hostReady { call("__board.play", playSpec(edges)) }
  }

  private func playSpec(_ edges: Set<String>) -> [String: Any] {
    ["edges": edges.sorted(), "interactive": loaded?["interactive"] as? Bool ?? false]
  }

  func stopPlaying() {
    guard playing != nil else { return }
    playing = nil
    if hostReady { webView.evaluateJavaScript("__board.stop()") }
  }

  func viewRect(_ rect: CGRect) -> CGRect {
    guard boardSize.width > 0 else { return .zero }
    let scroll = webView.scrollView
    let scale = webView.bounds.width / boardSize.width * scroll.zoomScale
    return CGRect(x: rect.minX * scale - scroll.contentOffset.x, y: rect.minY * scale - scroll.contentOffset.y, width: rect.width * scale, height: rect.height * scale)
  }

  func sendTweaks(_ values: [String: TweakValue]) {
    guard let connection, let session, let data = try? Tweaks.json(values).data(),
      let values = try? JSONSerialization.jsonObject(with: data)
    else { return }
    let message: [String: Any] = ["type": "ryugi:tweaks", "action": "set", "connection": connection, "session": session, "values": values]
    perform { [weak self] in self?.call("__board.send", message) }
  }

  func reset() {
    boardId = nil
    address = nil
    loaded = nil
    connection = nil
    session = nil
    onEvent = nil
    onZoom = nil
    onPin = nil
    playing = nil
    interactive = false
    showPins([])
    webView.scrollView.setZoomScale(webView.scrollView.minimumZoomScale, animated: false)
    perform { [weak self] in self?.webView.evaluateJavaScript("__board.clear()") }
  }

  private func perform(_ action: @escaping () -> Void) {
    if hostReady { action() } else { queued = action }
  }

  private func call(_ function: String, _ argument: Any) {
    guard JSONSerialization.isValidJSONObject([argument]),
      let data = try? JSONSerialization.data(withJSONObject: [argument]),
      let json = String(data: data, encoding: .utf8)
    else { return }
    webView.evaluateJavaScript("\(function)(...\(json))")
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    guard webView.url?.scheme == BoardHostPage.scheme else { return }
    hostReady = true
    queued?()
    queued = nil
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    hostReady = false
    connection = nil
    session = nil
    queued = { [weak self] in
      guard let self else { return }
      load()
      if let playing { call("__board.play", playSpec(playing)) }
    }
    webView.load(URLRequest(url: BoardHostPage.url))
  }

  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    if action.targetFrame?.isMainFrame == false {
      let leaving = action.navigationType == .linkActivated || action.navigationType == .formSubmitted
      return playing != nil && leaving ? .cancel : .allow
    }
    return action.request.url?.scheme == BoardHostPage.scheme ? .allow : .cancel
  }

  fileprivate func received(_ body: Any) {
    guard JSONSerialization.isValidJSONObject(body), let data = try? JSONSerialization.data(withJSONObject: body),
      let message = try? JSONDecoder().decode(JSONValue.self, from: data)
    else { return }
    switch message["type"]?.string {
    case "host:loaded":
      let fresh = UUID().uuidString
      connection = fresh
      session = nil
      call("__board.send", ["type": "ryugi:tweaks", "action": "connect", "connection": fresh])
      if let playing { call("__board.play", playSpec(playing)) }
      onEvent?(.loaded)
    case "ryugi:board:ready":
      if let runtimeVersion, message["version"]?.string != runtimeVersion { return }
      onEvent?(.ready)
    case "ryugi:board:error":
      if let runtimeVersion, message["version"]?.string != runtimeVersion { return }
      onEvent?(.failed(message["message"]?.string ?? ""))
    case "ryugi:board:interacted":
      onEvent?(.interacted)
    case "ryugi:board:changed":
      onEvent?(.changed)
    case "ryugi:tweaks:ready":
      readTweaks(message)
    case "ryugi:flow:ready":
      guard let playing else { return }
      onEvent?(.hotspots(Set(message["edges"]?.array?.compactMap(\.string) ?? []).intersection(playing)))
    case "ryugi:flow:hotspot":
      guard let playing, let edge = message["edge"]?.string, playing.contains(edge) else { return }
      onEvent?(.hotspot(edge))
    case "ryugi:flow:miss":
      guard let playing else { return }
      let rects = (message["rects"]?.array ?? []).compactMap { item -> HotspotRect? in
        guard let edge = item["edge"]?.string, playing.contains(edge), let x = item["x"]?.number, let y = item["y"]?.number,
          let w = item["w"]?.number, let h = item["h"]?.number
        else { return nil }
        return HotspotRect(edge: edge, rect: CGRect(x: x, y: y, width: w, height: h))
      }
      onEvent?(.miss(rects))
    default:
      break
    }
  }

  private func readTweaks(_ message: JSONValue) {
    guard let connection, message["connection"]?.string == connection, let next = message["session"]?.string else { return }
    if let session, session != next { return }
    session = next
    var declaration = Tweaks.read(message["schema"])
    if let error = message["error"]?.string, !error.isEmpty {
      declaration = TweakDeclaration(schema: nil, error: error)
    }
    onEvent?(.tweaks(declaration))
  }
}
