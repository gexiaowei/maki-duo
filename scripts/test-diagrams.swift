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

// Security regression: XSS payloads, inline event handlers, dangerous URLs, forged internal cards, and CSP
window.__xssFired = false;
await renderMakiDocument({
  markdown: [
    '# Security Check',
    '<u>Safe underline</u> and <kbd>⌘K</kbd>',
    '<script>window.__xssFired = true;</script>',
    '<img src="x" onerror="window.__xssFired = true">',
    '<svg onload="window.__xssFired = true"><circle cx="5" cy="5" r="4"/></svg>',
    '<iframe src="https://example.com"></iframe>',
    '<a id="js-link" href="javascript:window.__xssFired=true">JS Link</a>',
    '<a id="data-link" href="data:text/html,<script>alert(1)</script>">Data Link</a>',
    '<button class="maki-mini-btn" data-maki-action="copy-code" data-raw="evil">Forged Button</button>',
    '<span id="css-leak" style="background: url(https://evil.example/leak)">CSS</span>'
  ].join('\n\n'),
  config: {theme: 'typora', isDark: false}
});
await new Promise(r => setTimeout(r, 80));
check(window.__xssFired === false, 'XSS payload must not execute');
check(document.querySelector('#doc-container u')?.textContent === 'Safe underline', 'Safe <u> HTML preserved');
check(document.querySelector('#doc-container kbd')?.textContent === '⌘K', 'Safe <kbd> HTML preserved');
check(!document.querySelector('#doc-container script'), '<script> stripped');
check(!document.querySelector('#doc-container iframe'), '<iframe> stripped');
check(!document.querySelector('#doc-container button'), 'Untrusted <button> stripped');
check(!document.querySelector('#doc-container [onerror]'), 'onerror attribute stripped');
check(!document.querySelector('#doc-container [onload]'), 'onload attribute stripped');
check(!document.getElementById('js-link')?.hasAttribute('href'), 'javascript: href stripped');
check(!document.getElementById('data-link')?.hasAttribute('href'), 'data:text/html href stripped');
check(!document.getElementById('css-leak')?.hasAttribute('style'), 'CSS url() exfiltration stripped');

let fetchBlocked = false;
try {
  await fetch('https://example.com');
} catch (_) {
  fetchBlocked = true;
}
check(fetchBlocked, 'CSP connect-src blocks outbound fetch()');

// Incremental block-level DOM diffing check: editing an upper paragraph keeps unchanged diagrams & images mounted
await renderMakiDocument({
  markdown: '# Incremental Heading\n\nFirst paragraph.\n\n~~~mermaid\nflowchart LR\n  X --> Y\n~~~\n\nTail paragraph.',
  config: {theme: 'typora', isDark: false}
});
const keptCard = document.querySelector('#doc-container .maki-diagram-card');
const keptSvg = keptCard.querySelector('svg');
check(keptCard && keptSvg, 'Initial diagram mounted');
check(keptCard.dataset.lineStart === '5', 'Initial diagram lineStart is 5');

await renderMakiDocument({
  markdown: '# Incremental Heading\n\nFirst paragraph edited!\n\nInserted extra paragraph.\n\n~~~mermaid\nflowchart LR\n  X --> Y\n~~~\n\nTail paragraph.',
  config: {theme: 'typora', isDark: false}
});
const afterCard = document.querySelector('#doc-container .maki-diagram-card');
const afterSvg = afterCard.querySelector('svg');
check(afterCard === keptCard && afterSvg === keptSvg, 'Unchanged diagram DOM node & SVG preserved across edits above it');
check(afterCard.dataset.lineStart === '7', 'Reused diagram lineStart updated in place from 5 to 7');

// Regression 1: Descendant source line mappings (e.g. task list nested inside blockquote) shift cleanly on block reuse
await renderMakiDocument({
  markdown: '# Top\n\n> - [ ] Quoted task A\n> - [x] Quoted task B',
  config: {theme: 'typora', isDark: false}
});
const keptQuote = document.querySelector('#doc-container blockquote');
const nestedList = keptQuote.querySelector('ul');
check(nestedList && nestedList.dataset.lineStart === '3', 'Initial nested task list lineStart is 3, got ' + nestedList?.dataset.lineStart);

await renderMakiDocument({
  markdown: '# Top\n\nInserted 1\n\nInserted 2\n\n> - [ ] Quoted task A\n> - [x] Quoted task B',
  config: {theme: 'typora', isDark: false}
});
const afterQuote = document.querySelector('#doc-container blockquote');
check(afterQuote === keptQuote, 'Blockquote element reused');
check(afterQuote.querySelector('ul').dataset.lineStart === '7', 'Nested task list lineStart shifted to 7, got ' + afterQuote.querySelector('ul').dataset.lineStart);

// Regression 2: Rapid overlapping renderMakiDocument calls never leave retained diagram cards unrendered
const origMermaidRender = window.mermaid.render.bind(window.mermaid);
window.mermaid.render = async function(id, code) {
  await new Promise(r => setTimeout(r, 45));
  return origMermaidRender(id, code);
};
try {
  const p1 = renderMakiDocument({
    markdown: '# Overlap\n\nPara v1\n\n~~~mermaid\nflowchart LR\n  UniqOverlapA --> UniqOverlapB\n~~~',
    config: {theme: 'typora', isDark: false}
  });
  await new Promise(r => setTimeout(r, 10));
  const p2 = renderMakiDocument({
    markdown: '# Overlap\n\nPara v2 edited while Mermaid in flight\n\n~~~mermaid\nflowchart LR\n  UniqOverlapA --> UniqOverlapB\n~~~',
    config: {theme: 'typora', isDark: false}
  });
  // Only await p2 (the superseding render), proving p2 waits for retained in-flight diagrams started by p1
  await p2;
  const overlapSvg = document.querySelector('#doc-container .maki-diagram-stage svg');
  check(!!overlapSvg, 'Retained diagram card finished rendering despite overlapping renderMakiDocument call');
  await p1;
} finally {
  window.mermaid.render = origMermaidRender;
}

// Regression 3: Switching custom themes with identical isDark but different diagramAccent invalidates diagram SVG cache
const sameDiagramMD = '# Theme Cache\n\n~~~dot\ndigraph G { NodeA -> NodeB; }\n~~~';
await renderMakiDocument({
  markdown: sameDiagramMD,
  config: {theme: 'custom:green', isDark: false, diagramAccent: '#0f9d58', diagramCanvas: '#f5fbf7'}
});
const greenStroke = document.querySelector('#doc-container .maki-diagram-stage svg g.node path, #doc-container .maki-diagram-stage svg g.node polygon, #doc-container .maki-diagram-stage svg g.node ellipse')?.getAttribute('stroke')?.toLowerCase();
check(greenStroke === '#0f9d58', 'Expected green stroke #0f9d58, got ' + greenStroke);

await renderMakiDocument({
  markdown: sameDiagramMD,
  config: {theme: 'custom:crimson', isDark: false, diagramAccent: '#dc2626', diagramCanvas: '#fff8f8'}
});
const crimsonStroke = document.querySelector('#doc-container .maki-diagram-stage svg g.node path, #doc-container .maki-diagram-stage svg g.node polygon, #doc-container .maki-diagram-stage svg g.node ellipse')?.getAttribute('stroke')?.toLowerCase();
check(crimsonStroke === '#dc2626', 'Expected crimson stroke #dc2626 after theme override change, got ' + crimsonStroke);

// Regression 4: Top-level text nodes alongside raw HTML blocks reconcile cleanly
await renderMakiDocument({
  markdown: '<div>raw block</div>\nhello\n',
  config: {theme: 'typora', isDark: false}
});
const keptRawDiv = document.querySelector('#doc-container > div');
check(document.getElementById('doc-container').textContent.includes('hello'), 'Initial top-level text node rendered');

await renderMakiDocument({
  markdown: '<div>raw block</div>\nworld\n',
  config: {theme: 'typora', isDark: false}
});
check(document.querySelector('#doc-container > div') === keptRawDiv, 'Unchanged raw HTML div preserved');
check(document.getElementById('doc-container').textContent.includes('world') && !document.getElementById('doc-container').textContent.includes('hello'), 'Top-level text node updated from hello to world');

// Regression 5: Changing plantUMLServer invalidates retained PlantUML cards and retries rendering
let pumlCalls = 0;
const origBridgeForPuml = postBridge;
postBridge = (msg) => {
  if (msg.type === 'renderPlantUML') {
    pumlCalls += 1;
    receivePlantUMLResult(msg.slotId, '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 40"><text x="8" y="20">Call' + pumlCalls + '</text></svg>', null);
  } else {
    origBridgeForPuml(msg);
  }
};
try {
  const pumlMD = '# PlantUML\n\n~~~puml\n@startuml\nA -> B\n@enduml\n~~~';
  await renderMakiDocument({
    markdown: pumlMD,
    config: {theme: 'typora', isDark: false, plantUMLMode: 'custom_server', plantUMLServer: 'https://bad.internal/svg'}
  });
  check(pumlCalls === 1, 'Initial PlantUML render invoked');
  await renderMakiDocument({
    markdown: pumlMD,
    config: {theme: 'typora', isDark: false, plantUMLMode: 'custom_server', plantUMLServer: 'https://good.internal/svg'}
  });
  check(pumlCalls === 2, 'Changing plantUMLServer invalidates retained card and triggers re-render');
} finally {
  postBridge = origBridgeForPuml;
}

// Regression 6: Preview inline table edits preserve scroll position, suppress spurious scroll echo, and retain active row/column state across re-render
const fillerParagraphs = Array.from({ length: 45 }, (_, idx) => `Paragraph ${idx + 1}: filler content above table to create vertical scroll range.`).join('\n\n');
const baseTable = [
  '| Col A | Col B |',
  '| --- | --- |',
  '| R1A | R1B |',
  '| R2A | R2B |'
].join('\n');
const tailParagraphs = Array.from({ length: 20 }, (_, idx) => `Tail ${idx + 1}: content below table.`).join('\n\n');
const tallTableDoc = `# Top Heading\n\n${fillerParagraphs}\n\n${baseTable}\n\n${tailParagraphs}`;

await renderMakiDocument({
  markdown: tallTableDoc,
  config: { theme: 'typora', isDark: false, enableTableInlineEdit: true }
});
const tableWrapBefore = document.querySelector('#doc-container .maki-table-wrap');
check(!!tableWrapBefore, 'Interactive table wrapper rendered');
const tableTopY = Math.max(200, Math.round(tableWrapBefore.getBoundingClientRect().top + window.scrollY - 60));
window.scrollTo({ top: tableTopY, behavior: 'auto' });
await new Promise(r => setTimeout(r, 40));
const targetScrollY = window.scrollY;
check(targetScrollY > 150, 'Preview scrolled down to table at ' + targetScrollY);

let capturedTableUpdate = null;
let spuriousScrollEvents = 0;
const origBridgeForTable = postBridge;
postBridge = (msg) => {
  if (msg.type === 'updateTable') {
    capturedTableUpdate = msg;
  } else if (msg.type === 'previewScrolled') {
    spuriousScrollEvents += 1;
  } else {
    origBridgeForTable(msg);
  }
};
try {
  // Select second row, second column, then simulate table row insertion + Swift round-trip renderMakiDocument
  const secondRowSecondCell = tableWrapBefore.querySelectorAll('tbody tr')[1].children[1];
  secondRowSecondCell.click();
  check(tableWrapBefore._makiTableState.activeRowIdx === 1 && tableWrapBefore._makiTableState.activeColIdx === 1, 'Activated cell recorded active row=1 col=1');

  const updatedTableDoc = `# Top Heading\n\n${fillerParagraphs}\n\n${baseTable}\n|  |  |\n\n${tailParagraphs}`;
  tableWrapBefore._makiTableState.activeRowIdx = 2;
  await renderMakiDocument({
    markdown: updatedTableDoc,
    config: { theme: 'typora', isDark: false, enableTableInlineEdit: true }
  });
  await new Promise(r => setTimeout(r, 40));

  const tableWrapAfter = document.querySelector('#doc-container .maki-table-wrap');
  check(tableWrapAfter && tableWrapAfter !== tableWrapBefore, 'Modified table block reconciled cleanly');
  check(tableWrapAfter.querySelectorAll('tbody tr').length === 3, 'Updated table has 3 body rows');
  check(Math.abs(window.scrollY - targetScrollY) <= 2, 'Preview scrollY preserved across table re-render: expected ' + targetScrollY + ', got ' + window.scrollY);
  check(spuriousScrollEvents === 0, 'No spurious previewScrolled echo emitted during table DOM reconciliation');
  check(tableWrapAfter._makiTableState.activeRowIdx === 2 && tableWrapAfter._makiTableState.activeColIdx === 1, 'Active table row/col state preserved across reconciliation');

  // Deliberate Tab navigation reveals off-screen target cells without jumping to top
  const bodyRowsAfter = tableWrapAfter.querySelectorAll('tbody tr');
  const lastRowAbsTop = bodyRowsAfter[2].getBoundingClientRect().top + window.scrollY;
  window.scrollTo({ top: Math.max(0, Math.round(lastRowAbsTop - window.innerHeight + 6)), behavior: 'auto' });
  await new Promise(r => setTimeout(r, 30));
  const row1LastCell = bodyRowsAfter[1].children[1];
  const row2FirstCell = bodyRowsAfter[2].children[0];
  check(row2FirstCell.getBoundingClientRect().bottom > window.innerHeight, 'Third body row starts partially below viewport fold');
  row1LastCell.dispatchEvent(new KeyboardEvent('keydown', { key: 'Tab', bubbles: true, cancelable: true }));
  await new Promise(r => setTimeout(r, 30));
  check(row2FirstCell.getBoundingClientRect().bottom <= window.innerHeight + 2, 'Tab navigation reveals off-screen destination cell');
  check(window.scrollY > 100, 'Tab navigation did not reset scroll to top');
} finally {
  postBridge = origBridgeForTable;
}

// Verify AI diagram pre-flight validator & candidate preview UI flags
check((await validateMakiDiagram('mermaid', 'flowchart TD\n  A["下单"] --> B["锁库存"]')) === '', 'Valid Mermaid passes pre-flight validation');
check((await validateMakiDiagram('dot', 'digraph G { A -> B; }')) === '', 'Valid DOT passes pre-flight validation');
check((await validateMakiDiagram('nomnoml', '[Order] -> [Stock]')) === '', 'Valid Nomnoml passes pre-flight validation');
check((await validateMakiDiagram('markmap', '# Root\n- Child A\n- Child B')) === '', 'Valid Markmap passes pre-flight validation');
check((await validateMakiDiagram('mermaid', 'flowchart TD\n  A[broken --> B')) !== '', 'Broken Mermaid fails pre-flight validation with error detail');
check((await validateMakiDiagram('dot', 'digraph G { A -> ')) !== '', 'Broken DOT fails pre-flight validation with error detail');

await renderMakiDocument({
  markdown: '```mermaid\nflowchart TD\n  A["Node"] --> B["Done"]\n```',
  config: {theme: 'typora', isDark: false, enableAI: true, isAICandidatePreview: true}
});
check(document.documentElement.getAttribute('data-ai-enabled') === 'true', 'Sets data-ai-enabled attribute');
check(document.documentElement.getAttribute('data-ai-candidate') === 'true', 'Sets data-ai-candidate attribute');
const aiEditBtn = document.querySelector('[data-maki-action="ai-diagram-edit"]');
check(!!aiEditBtn && getComputedStyle(aiEditBtn).display !== 'none', 'AI Edit button visible on diagram card when enableAI is true');
const candidateBanner = document.getElementById('maki-ai-candidate-banner');
check(!!candidateBanner && getComputedStyle(candidateBanner).display === 'flex', 'AI candidate live preview banner visible during review');

const reviewMarkdown = '- [ ] Review\n\n| Name | Value |\n| --- | --- |\n| A | B |';
for (const isAICandidatePreview of [false, true, false]) {
  await renderMakiDocument({markdown: reviewMarkdown, config: {enableTableInlineEdit: true, isAICandidatePreview}});
  check(document.querySelector('#doc-container input[type="checkbox"]')?.disabled === isAICandidatePreview,
        'Task writeback must match candidate state');
  check(Boolean(document.querySelector('#doc-container .maki-table-toolbar')) === !isAICandidatePreview,
        'Table writeback must match candidate state');
}

// Verify Preview-Mode Inline Block Editing (⌘3) UI flags, button visibility, sanitization, and clean export
const blockEditDoc = `# Heading\n\nParagraph text.\n\n\`\`\`swift\nlet x = 1\n\`\`\`\n\n\`\`\`mermaid\nflowchart TD\n  A --> B\n\`\`\`\n\n<div data-maki-action="edit-block" class="maki-block-editor">untrusted</div>`;

await renderMakiDocument({
  markdown: blockEditDoc,
  config: { theme: 'typora', isDark: false, enableBlockInlineEdit: false, isAICandidatePreview: false }
});
check(document.documentElement.getAttribute('data-block-edit') === 'false', 'Split/auxiliary preview keeps data-block-edit=false');
const codeEditBtnOff = document.querySelector('.maki-code-card [data-maki-action="edit-block"]');
check(!!codeEditBtnOff && getComputedStyle(codeEditBtnOff).display === 'none', 'Code inline edit button hidden when block editing disabled');
const appendZoneEl = document.getElementById('maki-append-zone');
check(!!appendZoneEl && getComputedStyle(appendZoneEl).display === 'none', 'Append zone hidden when block editing disabled');

await renderMakiDocument({
  markdown: blockEditDoc,
  config: { theme: 'typora', isDark: false, enableBlockInlineEdit: true, isAICandidatePreview: false }
});
check(document.documentElement.getAttribute('data-block-edit') === 'true', 'Preview-only mode enables data-block-edit=true');
const codeEditBtnOn = document.querySelector('.maki-code-card [data-maki-action="edit-block"]');
const diagEditBtnOn = document.querySelector('.maki-diagram-card .maki-diagram-actions [data-maki-action="edit-block"]');
check(!!codeEditBtnOn && getComputedStyle(codeEditBtnOn).display !== 'none', 'Code inline edit button visible in preview-only mode');
check(!!diagEditBtnOn && getComputedStyle(diagEditBtnOn).display !== 'none', 'Diagram inline edit button visible in preview-only mode');
check(getComputedStyle(appendZoneEl).display === 'block', 'Append zone visible in preview-only mode');
check(!document.querySelector('#doc-container div[data-maki-action="edit-block"]'), 'Untrusted HTML data-maki-action="edit-block" stripped by sanitizer');

// Verify inline block draft survives appearance/config-only re-renders and flushes cleanly for Save (⌘S)
const origBridgeForBlockEdit = postBridge;
const blockBridgeEvents = [];
postBridge = function(payload) {
  blockBridgeEvents.push(payload);
};
try {
  const paraBlock = document.querySelector('#doc-container > p[data-line-start="3"]');
  check(!!paraBlock, 'Located editable paragraph block at line 3');
  openInlineBlockEditor(paraBlock);
  const ta1 = document.querySelector('.maki-block-editor .maki-block-textarea');
  check(!!ta1 && ta1.value === 'Paragraph text.', 'Inline editor opened with raw block Markdown');
  ta1.value = 'Paragraph text edited in place.';
  ta1.setSelectionRange(10, 14);

  // Trigger a config-only render (light -> dark mode flip) with identical Markdown
  await renderMakiDocument({
    markdown: blockEditDoc,
    config: { theme: 'typora', isDark: true, enableBlockInlineEdit: true, isAICandidatePreview: false }
  });
  const taAfterDarkFlip = document.querySelector('.maki-block-editor .maki-block-textarea');
  check(!!taAfterDarkFlip && taAfterDarkFlip.value === 'Paragraph text edited in place.', 'Pending inline edit draft preserved across dark/light appearance render');
  check(taAfterDarkFlip.selectionStart === 10 && taAfterDarkFlip.selectionEnd === 14, 'Inline editor selection preserved across config-only render');

  // Flush pending inline edit (as invoked by ⌘S Save)
  const flushedBlock = window.flushMakiInlineEdit();
  check(flushedBlock && flushedBlock.kind === 'updateBlock' && flushedBlock.startLine === 3 && flushedBlock.endLine === 3 && flushedBlock.markdown === 'Paragraph text edited in place.',
        'flushMakiInlineEdit returns uncommitted block Markdown for Save');
  check(!document.querySelector('.maki-block-editor'), 'flushMakiInlineEdit closes inline editor after flushing');

  // Re-open, type uncommitted text, then disable block editing (e.g. AI candidate preview) -> must flush via bridge
  const paraBlock2 = document.querySelector('#doc-container > p[data-line-start="3"]');
  openInlineBlockEditor(paraBlock2);
  const ta2 = document.querySelector('.maki-block-editor .maki-block-textarea');
  ta2.value = 'Flushed on mode disable';
  blockBridgeEvents.length = 0;
  await renderMakiDocument({
    markdown: blockEditDoc,
    config: { theme: 'typora', isDark: true, enableBlockInlineEdit: false, isAICandidatePreview: false }
  });
  check(blockBridgeEvents.some(e => e.type === 'updateBlock' && e.startLine === 3 && e.markdown === 'Flushed on mode disable'),
        'Disabling block editing flushes uncommitted draft before tearing down');

  // Verify append-block editor also survives config-only renders and flushes cleanly
  await renderMakiDocument({
    markdown: blockEditDoc,
    config: { theme: 'typora', isDark: false, enableBlockInlineEdit: true, isAICandidatePreview: false }
  });
  openAppendBlockEditor();
  const appendTa = document.querySelector('#maki-append-zone .maki-block-textarea');
  check(!!appendTa, 'Append block editor opened');
  appendTa.value = 'Appended footer note';
  await renderMakiDocument({
    markdown: blockEditDoc,
    config: { theme: 'github', isDark: false, enableBlockInlineEdit: true, isAICandidatePreview: false }
  });
  const appendTaAfterTheme = document.querySelector('#maki-append-zone .maki-block-textarea');
  check(!!appendTaAfterTheme && appendTaAfterTheme.value === 'Appended footer note', 'Append block draft preserved across theme change');
  const flushedAppend = window.flushMakiInlineEdit();
  check(flushedAppend && flushedAppend.kind === 'appendBlock' && flushedAppend.markdown === 'Appended footer note',
        'flushMakiInlineEdit returns pending appended block');
} finally {
  postBridge = origBridgeForBlockEdit;
}

await renderMakiDocument({
  markdown: blockEditDoc,
  config: { theme: 'typora', isDark: false, enableBlockInlineEdit: true, isAICandidatePreview: true }
});
check(document.documentElement.getAttribute('data-block-edit') === 'false', 'AI candidate preview disables block inline editing');
check(getComputedStyle(appendZoneEl).display === 'none', 'Append zone hidden during AI candidate preview');

const cleanExport = await prepareMakiExport({
  markdown: '# Clean Export\n\nBody copy.\n',
  config: { theme: 'typora', isDark: false, enableBlockInlineEdit: true }
});
check(document.documentElement.getAttribute('data-block-edit') === 'false', 'Export mode disables data-block-edit');
check(getComputedStyle(appendZoneEl).display === 'none', 'Export mode hides append zone');
check(!cleanExport.bodyHTML.includes('maki-block-editor') && !cleanExport.bodyHTML.includes('maki-append-zone'), 'Export bodyHTML contains no inline editor chrome');

return 'Passed diagram, custom theme, preview security, incremental DOM diff, inline block edit, and AI diagram validation checks';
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
