// Run with swift scripts/test-diagrams.swift from the repository root on macOS.
import AppKit
import WebKit

let app = NSApplication.shared
let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 800))
let files = FileManager.default
let assets = URL(fileURLWithPath: "Sources/MakiDuo/Resources/PreviewAssets")
let testRoot = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)

let checks = #"""
const wide = document.createElement('canvas');
wide.width = 960;
wide.height = 240;
const markdown = `
![Small image](data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==)

![Wide image](${wide.toDataURL()})

~~~mermaid
flowchart TD
  A[请求] -->|提交| B
  subgraph Workers[异步处理]
    B[Relay<br/>投递] --> C[Worker]
  end
~~~
~~~mermaid
sequenceDiagram
  autonumber
  Client->>Gateway: POST /v1/orders (X-Idempotency-Key)
  Gateway->>OrderService: CreateOrder
  OrderService->>PostgreSQL: COMMIT
~~~
~~~mermaid
erDiagram
  TENANT ||--o{ ORDER : places
  ORDER {
    bigint id PK
    varchar idempotency_key UK
  }
~~~
~~~mermaid
stateDiagram-v2
  Created --> Paid: 支付回调成功
~~~
~~~mermaid
classDiagram
  class Router {
    +resolve(href, baseDir) LinkRouteAction
  }
~~~
~~~mermaid
gantt
  dateFormat YYYY-MM-DD
  section 测试
  开发 :done, d, 2026-12-01, 9d
  发布 :active, after d, 9d
~~~
~~~mermaid
pie
  "A" : 42
  "B" : 28
  "C" : 18
  "D" : 12
~~~
~~~dot
digraph D { a [shape=diamond]; a -> b [label="调用"]; }
~~~
~~~graphviz
digraph C { subgraph cluster_app { label="业务层"; a; b; } a -> b; }
~~~
~~~nomnoml
[Order] -> [<database>Repository|+save(agg)]
~~~
~~~markmap
# 根节点
## 第二层
- A long label for width testing
~~~
~~~puml
@startuml
A -> B
@enduml
~~~
`;
function check(ok, message) { if (!ok) throw new Error(message); }
function checkFittedWidth(image) {
  const parent = image.parentElement;
  const style = getComputedStyle(parent);
  const width = parent.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
  const name = parent.id || image.alt;
  const rect = image.getBoundingClientRect();
  const source = image.viewBox?.baseVal;
  const intrinsicWidth = source?.width ?? image.naturalWidth;
  const ratio = (source?.height ?? image.naturalHeight) / intrinsicWidth;
  check(Math.abs(rect.width - Math.min(width, intrinsicWidth)) < 1, 'Incorrect fitted width for ' + name);
  check(Math.abs(rect.height - rect.width * ratio) < 1, 'Distorted image: ' + name);
  check(parent.scrollWidth <= parent.clientWidth + 1, 'Horizontal overflow for ' + name);
}
for (const isDark of [true, false]) {
  const payload = {markdown, config: {isDark}};
  // Exercise the native bridge callback without starting a CLI or contacting a server.
  const bridge = postBridge;
  postBridge = message => {
    if (message.type === 'renderPlantUML') {
      receivePlantUMLResult(message.slotId,
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 150 40"><?plantuml-src a--b?><text fill="#000" x="8" y="20">User</text></svg>', null);
    } else bridge(message);
  };
  await renderMakiDocument(payload);
  const charts = Array.from(document.querySelectorAll('.maki-diagram-stage > svg'));
  check(charts.length === 12, 'Missing diagram: ' + document.querySelector('.maki-syntax-banner.visible')?.textContent);
  const [flow, seq, er, state, uml, gantt, pie, dot, graph, nom, map, plant] = charts;
  check(flow.querySelector('.maki-group-title') && graph.querySelector('.maki-group-title'), 'Group titles');
  const images = document.querySelectorAll('#doc-container p img');
  check(images.length === 2, 'Missing test images');
  for (const image of images) {
    await image.decode();
    checkFittedWidth(image);
  }
  charts.forEach(checkFittedWidth);
  check((getComputedStyle(document.documentElement).colorScheme === 'dark') === isDark, 'Scrollbar theme');
  check(getComputedStyle(er.querySelector('.attributeBoxOdd')).fill !== getComputedStyle(er.querySelector('.entityLabel')).fill, 'ER contrast');
  check(getComputedStyle(state.querySelector('span.edgeLabel')).borderRadius !== '0px', 'State label');
  check(uml.querySelector('.classTitle ~ foreignObject span').getBoundingClientRect().right <=
    uml.querySelector('rect.outer').getBoundingClientRect().right - 8, 'UML member padding');
  const ticks = [...gantt.querySelectorAll('.tick text')].filter(t => getComputedStyle(t).visibility !== 'hidden');
  check(ticks.length > 1 && ticks.every((t,i) => !i || t.getBoundingClientRect().left >
    ticks[i-1].getBoundingClientRect().right), 'Gantt date overlap');
  check(new Set([...pie.querySelectorAll('.pieCircle')].map(p => getComputedStyle(p).fill)).size === 4, 'Pie palette');
  check(dot.querySelector('g.node polygon'), 'Diamond converted to rectangle');
  check(nom.querySelector('ellipse').parentNode.querySelector('rect').getAttribute('stroke') === 'none', 'Cylinder outline');
  check(map.querySelector('rect').getAttribute('rx') === '8', 'Mindmap corners');
  check(!plant.outerHTML.includes('plantuml-src'), 'Invalid XML metadata');
  openDiagramLightbox(seq.closest('.maki-diagram-card').dataset.slot, 'Mermaid');
  check(document.querySelector('#lb-transform-box svg').getBoundingClientRect().width <= innerWidth, 'Lightbox width');
  closeLightbox();
  for (const chart of charts) {
    const xml = new XMLSerializer().serializeToString(chart);
    check(!new DOMParser().parseFromString(xml, 'image/svg+xml').querySelector('parsererror'), 'Invalid SVG');
    const url = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('PNG timeout: ' + chart.parentNode.id)), 5000);
      rasterizeSVGToPNG(chart, data => { clearTimeout(timer); resolve(data); });
    });
    const img = new Image();
    img.src = url;
    await img.decode();
    check(img.naturalWidth === (Math.ceil(chart.viewBox.baseVal.width) + 64) * 2, 'PNG size');
  }
  const snapshot = await prepareMakiExport(payload);
  check(snapshot.bodyHTML.includes('maki-group-title'), 'HTML export');
  document.querySelectorAll('#doc-container p img, .maki-diagram-stage > svg').forEach(checkFittedWidth);
  document.documentElement.classList.remove('maki-export-clean');
  postBridge = bridge;
}
const local = {markdown: '# Local image test\n\n![Missing](../missing.png)', config: {isDark: true}};
await renderMakiDocument(local);
check(document.querySelector('#doc-container img').loading === 'lazy', 'Live preview should defer local images');
await prepareMakiExport(local);
check(document.querySelector('#doc-container img').loading !== 'lazy', 'Export should load all local images');
check(document.querySelector('#doc-container h1').textContent === 'Local image test', 'Missing image hid text');

// Verify custom theme CSS injection, DiagramTheme accent override, and export style retention
const customPayload = {
  markdown: '# Custom Theme\n\n~~~mermaid\nflowchart LR\n  A[Start] --> B[End]\n~~~',
  config: {
    theme: 'custom:test-mint',
    isDark: false,
    forceDark: false,
    customCSS: 'html[data-theme="custom:test-mint"] { --bg: #f5fbf7; --accent: #0f9d58; }',
    diagramAccent: '#0f9d58',
    diagramCanvas: '#f5fbf7'
  }
};
await renderMakiDocument(customPayload);
check(getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() === '#0f9d58', 'Custom CSS variable applied');
check(DiagramTheme.colors(false).accent === '#0f9d58', 'Custom diagram accent override applied');
const customExport = await prepareMakiExport(customPayload);
check(customExport.inlineStyleText.includes('--accent: #0f9d58'), 'Export snapshot retains custom theme CSS');
check(customExport.computedBackgroundHex === '#F5FBF7', 'Export snapshot measures opaque custom background');
document.documentElement.classList.remove('maki-export-clean');

// Verify translucent body background is alpha-composited over root canvas rather than dropping alpha
const translucentExport = await prepareMakiExport({
  markdown: '# Translucent Body',
  config: {
    theme: 'typora',
    isDark: false,
    customCSS: 'html { background: #ffffff; } body { background: rgba(0, 0, 0, 0.05) !important; }'
  }
});
check(translucentExport.computedBackgroundHex === '#F2F2F2', 'Translucent body background should composite to #F2F2F2, got ' + translucentExport.computedBackgroundHex);
document.documentElement.classList.remove('maki-export-clean');

// Switching back to built-in theme clears custom CSS and diagram overrides
await renderMakiDocument({markdown: '# Back to Builtin', config: {theme: 'typora', isDark: false}});
check(document.getElementById('maki-custom-theme-style').textContent === '', 'Custom CSS cleared on built-in theme');
check(DiagramTheme.colors(false).accent === '#0284c7', 'Diagram accent restored on built-in theme');
return 'Passed diagram and custom theme checks for both themes';
"""#

func finish(_ status: Int32) -> Never {
    try? files.removeItem(at: testRoot)
    exit(status)
}

final class PreviewTests: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.callAsyncJavaScript(checks, arguments: [:], in: nil, in: .page) { result in
            switch result {
            case .success(let message):
                print(message)
                finish(0)
            case .failure(let error):
                print((error as NSError).userInfo)
                finish(1)
            }
        }
    }
}

let delegate = PreviewTests()
webView.navigationDelegate = delegate
try files.copyItem(at: assets, to: testRoot)
let page = testRoot.appendingPathComponent("preview.html")
let html = try String(contentsOf: page, encoding: .utf8)
try html.replacingOccurrences(of: "maki://bundle/", with: "./").write(to: page, atomically: true, encoding: .utf8)
webView.loadFileURL(page, allowingReadAccessTo: testRoot)
DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
    print("Diagram tests timed out")
    finish(1)
}
app.run()
