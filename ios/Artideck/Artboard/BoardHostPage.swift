import Foundation
import WebKit

enum BoardHostPage {
  static let scheme = "artideck-board"
  static let url = URL(string: "\(scheme)://host/board.html")!
  static let sameSiteSandbox = "allow-scripts allow-same-origin allow-forms allow-popups allow-modals allow-downloads"

  static let html = #"""
  <!doctype html>
  <html>
  <head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,minimum-scale=1,maximum-scale=5,user-scalable=yes">
  <style>
  html,body{margin:0;padding:0;background:transparent;overflow-x:hidden;-webkit-user-select:none;user-select:none}
  #stage{position:relative;overflow:hidden;width:100%}
  iframe{border:0;position:absolute;left:0;top:0;transform-origin:0 0;background:#fff}
  </style>
  </head>
  <body>
  <div id="stage"></div>
  <script>
  (() => {
    const native = window.webkit.messageHandlers.board;
    const stage = document.getElementById('stage');
    let frame = null;
    let size = { w: 1, h: 1 };
    let interactive = false;
    let playing = null;
    const plain = (value) => !!value && typeof value === 'object' && !Array.isArray(value);
    const fit = () => {
      if (!frame) return;
      const k = document.documentElement.clientWidth / size.w;
      frame.style.transform = 'scale(' + k + ')';
      stage.style.height = size.h * k + 'px';
    };
    const declared = (schema) => {
      if (schema === null) return null;
      if (!plain(schema)) return { version: null };
      return { version: schema.version, entries: plain(schema.controls) ? Object.entries(schema.controls) : null };
    };
    window.__board = {
      load(spec) {
        if (frame) frame.remove();
        size = { w: spec.w, h: spec.h };
        frame = document.createElement('iframe');
        frame.setAttribute('sandbox', spec.sandbox);
        frame.style.width = spec.w + 'px';
        frame.style.height = spec.h + 'px';
        interactive = spec.live === true;
        frame.style.pointerEvents = interactive || playing ? 'auto' : 'none';
        frame.addEventListener('load', () => native.postMessage({ type: 'host:loaded' }));
        frame.src = spec.src;
        stage.appendChild(frame);
        fit();
      },
      interactive(on) {
        interactive = on;
        if (frame) frame.style.pointerEvents = on || playing ? 'auto' : 'none';
      },
      play(spec) {
        playing = spec;
        if (!frame) return;
        frame.style.pointerEvents = 'auto';
        if (frame.contentWindow)
          frame.contentWindow.postMessage({ type: 'ryugi:flow:play', edges: spec.edges, interactive: spec.interactive }, '*');
      },
      stop() {
        playing = null;
        if (!frame) return;
        frame.style.pointerEvents = interactive ? 'auto' : 'none';
        if (frame.contentWindow) frame.contentWindow.postMessage({ type: 'ryugi:flow:stop' }, '*');
      },
      send(message) {
        if (frame && frame.contentWindow) frame.contentWindow.postMessage(message, '*');
      },
      clear() {
        if (frame) frame.remove();
        frame = null;
        interactive = false;
        playing = null;
        stage.style.height = '0px';
      },
    };
    addEventListener('resize', fit);
    addEventListener('message', (event) => {
      if (!frame || event.source !== frame.contentWindow) return;
      const data = event.data;
      if (!plain(data) || typeof data.type !== 'string') return;
      const version = typeof data.version === 'string' ? data.version : null;
      switch (data.type) {
        case 'ryugi:board:ready':
          native.postMessage({ type: data.type, version, content: plain(data.content) ? data.content : null });
          break;
        case 'ryugi:board:error':
          if (typeof data.message === 'string' && data.message.length)
            native.postMessage({ type: data.type, version, message: data.message.slice(0, 500) });
          break;
        case 'ryugi:board:interacted':
        case 'ryugi:board:changed':
          native.postMessage({ type: data.type });
          break;
        case 'ryugi:flow:ready':
          if (Array.isArray(data.edges))
            native.postMessage({ type: data.type, edges: data.edges.filter((edge) => typeof edge === 'string').slice(0, 64) });
          break;
        case 'ryugi:flow:hotspot':
          if (typeof data.edge === 'string' && data.edge.length <= 256) native.postMessage({ type: data.type, edge: data.edge });
          break;
        case 'ryugi:flow:miss':
          native.postMessage({
            type: data.type,
            rects: (Array.isArray(data.rects) ? data.rects : [])
              .filter((r) => plain(r) && typeof r.edge === 'string' && [r.x, r.y, r.w, r.h].every(Number.isFinite))
              .slice(0, 64)
              .map((r) => ({ edge: r.edge, x: r.x, y: r.y, w: r.w, h: r.h })),
          });
          break;
        case 'ryugi:tweaks:ready':
          if (typeof data.session !== 'string' || !data.session || data.session.length > 128) return;
          if (data.error !== null && (typeof data.error !== 'string' || data.error.length > 512)) return;
          native.postMessage({
            type: data.type,
            connection: typeof data.connection === 'string' ? data.connection : '',
            session: data.session,
            error: data.error,
            schema: declared(data.schema),
          });
          break;
      }
    });
  })();
  </script>
  </body>
  </html>
  """#
}

final class BoardHostScheme: NSObject, WKURLSchemeHandler {
  func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
    let data = Data(BoardHostPage.html.utf8)
    let response = HTTPURLResponse(
      url: task.request.url ?? BoardHostPage.url,
      statusCode: 200,
      httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store"]
    )!
    task.didReceive(response)
    task.didReceive(data)
    task.didFinish()
  }

  func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
