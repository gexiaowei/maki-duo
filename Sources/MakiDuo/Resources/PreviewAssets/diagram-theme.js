// Styles inside SVG travel with the diagram to the lightbox, clipboard and standalone documents.
const DiagramTheme = (() => {
  const font = '-apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif';
  const mono = '"SF Mono", Menlo, Monaco, Consolas, monospace';
  let themeOverrides = null;
  function setOverrides(overrides) {
    themeOverrides = (overrides && typeof overrides === 'object') ? overrides : null;
  }
  const colors = dark => {
    const base = dark ? {
      canvas: '#181a20', card: '#1e293b', title: '#203a50', text: '#f8fafc', secondary: '#e2e8f0',
      accent: '#38bdf8', line: '#94a3b8', border: '#475569', group: '#1c2330', pill: '#262f40',
      done: '#21463f', active: '#203e65', critical: '#582d3e', green: '#5dd8b8', red: '#fb7185'
    } : {
      canvas: '#ffffff', card: '#ffffff', title: '#e6f3fc', text: '#1e293b', secondary: '#334155',
      accent: '#0284c7', line: '#64748b', border: '#94a3b8', group: '#f1f5f9', pill: '#f1f5f9',
      done: '#dcfce7', active: '#dbeafe', critical: '#ffe4e6', green: '#059669', red: '#be123c'
    };
    if (themeOverrides) {
      if (themeOverrides.accent) base.accent = themeOverrides.accent;
      if (themeOverrides.canvas) base.canvas = themeOverrides.canvas;
    }
    return base;
  };
  const series = ['#0369a1', '#6d44bf', '#087968', '#b45309', '#b63859', '#4759aa',
                  '#8d476f', '#4d711a', '#97522e', '#167185', '#605499', '#475569'];
  const context = document.createElement('canvas').getContext('2d');
  function measure(label, size, weight = 500) {
    context.font = weight + ' ' + size + 'px ' + font;
    return Math.ceil(context.measureText(label).width);
  }

  // Set metrics before Mermaid measures text. Enlarging labels after layout clips foreignObjects.
  function configureMermaid(dark) {
    const c = colors(dark);
    window.mermaid.initialize({
      startOnLoad: false, securityLevel: 'loose', theme: 'base',
      flowchart: { htmlLabels: true, curve: 'basis', padding: 14, nodeSpacing: 36, rankSpacing: 54,
                   subGraphTitleMargin: { top: 6, bottom: 22 } },
      sequence: { width: 126, height: 42, actorMargin: 32, messageMargin: 30,
                  actorFontFamily: font, messageFontFamily: font, messageFontSize: 13, actorFontSize: 14 },
      class: { padding: 14 },
      er: { fontSize: 14, entityPadding: 24, stroke: c.line },
      gantt: { useWidth: 840, leftPadding: 112, rightPadding: 64, barHeight: 26, barGap: 7,
               fontSize: 12, sectionFontSize: 13, topPadding: 56, gridLineStartPadding: 44 },
      themeVariables: {
        darkMode: dark, background: c.canvas, fontFamily: font, fontSize: '14px',
        primaryColor: c.card, primaryTextColor: c.text, primaryBorderColor: c.accent,
        secondaryColor: c.pill, secondaryTextColor: c.text, secondaryBorderColor: c.border,
        tertiaryColor: c.group, tertiaryTextColor: c.text, tertiaryBorderColor: c.border,
        textColor: c.text, lineColor: c.line, edgeLabelBackground: c.pill,
        actorBkg: c.card, actorBorder: c.accent, actorTextColor: c.text, actorLineColor: c.border,
        signalColor: c.line, signalTextColor: c.text, sequenceNumberColor: c.text,
        attributeBackgroundColorOdd: c.card, attributeBackgroundColorEven: c.group,
        pieStrokeColor: c.canvas, pieOuterStrokeColor: c.canvas, pieStrokeWidth: '2px',
        pieOpacity: '1', pieSectionTextColor: '#ffffff', pieSectionTextSize: '15px',
        pieLegendTextColor: c.text, pieLegendTextSize: '14px', pieTitleTextSize: '17px',
        ...Object.fromEntries(series.map((value, i) => ['pie' + (i + 1), value]))
      },
      themeCSS: `
        foreignObject div { line-height: 1.5; }
        .nodeLabel { font: 600 14px/1.5 ${font}; }
        .classTitle ~ foreignObject > div { padding: 0 6px; }
        .classTitle ~ foreignObject .nodeLabel {
          font: 500 13px/1.55 ${mono}; color: ${c.secondary};
        }
        .cluster-label .nodeLabel { font: 600 13px/1.5 ${font}; }
        span.edgeLabel {
          display: inline-block; font: 500 12px/18px ${font}; color: ${c.text};
          background-color: ${c.pill} !important; border: 1px solid ${c.border}; border-radius: 7px; padding: 1px 8px;
        }
        span.edgeLabel span.edgeLabel { border: none; padding: 0; }
        span.edgeLabel:empty { display: none; }
        g.edgeLabel, .edgeLabel p { background-color: transparent; }
        .node rect, rect.actor { fill: ${c.card}; stroke: ${c.accent}; stroke-width: 1.5px; }
        .cluster rect { fill: ${c.group}; stroke: ${c.border}; stroke-width: 1px; }
        .divider { stroke: ${c.border}; stroke-width: 1px; }
        .attributeBoxOdd, .attributeBoxEven { stroke: ${c.border}; stroke-width: 0.7px; }
        .entityBox { fill: ${c.title}; stroke: ${c.accent}; stroke-width: 1.5px; }
        .entityLabel, .relationshipLabel { fill: ${c.text}; font-weight: 500; }
        .entityBox + text { font-weight: 600; }
        .relationshipLabelBox { fill: ${c.pill}; stroke: ${c.border}; opacity: 1; }
        .actor-line, .loopLine { stroke: ${c.border}; stroke-width: 1px; }
        .labelBox { fill: ${c.pill}; stroke: ${c.border}; }
        .messageText, .loopText { paint-order: stroke; stroke: ${c.canvas}; stroke-width: 5px; stroke-linejoin: round; }
        .grid .tick line, .grid .domain { stroke: ${c.border}; stroke-width: 1px; }
        .grid .tick text { fill: ${c.secondary}; font: 500 12px ${font}; }
        .section { fill: ${c.group}; opacity: 0.45; }
        .section1, .section3 { fill: ${c.title}; opacity: 0.45; }
        .sectionTitle { fill: ${c.text}; font: 600 13px ${font}; }
        .task { fill: ${c.card}; stroke: ${c.accent}; stroke-width: 1.5px; }
        .task[class*="done"] { fill: ${c.done}; stroke: ${c.green}; }
        .task[class*="active"] { fill: ${c.active}; stroke: ${c.accent}; }
        .task[class*="crit"] { fill: ${c.critical}; stroke: ${c.red}; }
        .taskText, .taskTextOutsideLeft, .taskTextOutsideRight { fill: ${c.text}; font: 500 12px ${font}; }
        .titleText, .pieTitleText { font: 600 17px ${font}; fill: ${c.text}; }
        .slice { font: 600 15px ${font}; fill: white; }
        .legend text { font: 500 14px ${font}; fill: ${c.text}; }
      `
    });
  }

  function attrs(el, values) {
    for (const [key, value] of Object.entries(values)) el.setAttribute(key, value);
  }

  // Keep first and last dates. Measure the actual formatted strings, including custom axisFormat.
  function spaceTicks(grid) {
    const ticks = Array.from(grid.querySelectorAll('.tick text'));
    if (ticks.length < 2) return;
    // Use SVG units so document fit-to-page never changes the tick selection.
    const bounds = ticks.map(t => {
      const {x, width} = t.getBBox();
      const transforms = t.parentElement.transform.baseVal;
      const left = x + (transforms.numberOfItems ? transforms.getItem(0).matrix.e : 0);
      return {left, right: left + width};
    });
    let right = bounds[0].right;
    const limit = bounds.at(-1).left;
    for (let i = 1; i < ticks.length - 1; i++) {
      const box = bounds[i];
      if (box.left < right + 10 || box.right + 10 > limit) ticks[i].style.visibility = 'hidden';
      else right = box.right;
    }
  }

  function shape(name, values) {
    const el = document.createElementNS('http://www.w3.org/2000/svg', name);
    attrs(el, values);
    return el;
  }

  // Both renderers put group names below the edges in paint order. Reserve an opaque
  // title area on the same coordinate system so incoming edges stop behind the label.
  function groupTitles(svg, c) {
    svg.querySelectorAll('g.cluster').forEach(group => {
      const label = group.querySelector(':scope > .cluster-label, :scope > text');
      const frame = group.querySelector(':scope > rect, :scope > polygon, :scope > path');
      if (!frame) return;
      const box = frame.getBBox();
      if (frame.matches('polygon') && isBox(frame)) {
        frame.replaceWith(shape('rect', {x: box.x, y: box.y, width: box.width, height: box.height,
          rx: 8, fill: c.group, stroke: c.border, 'stroke-width': 1}));
      } else {
        frame.style.stroke = c.border;
        frame.style.fill = c.group;
      }
      if (!label) return;
      if (label.matches('text')) {
        attrs(label, {'font-family': font, 'font-size': 13, 'font-weight': 600, fill: c.text});
        if (label.getAttribute('text-anchor') === 'middle') {
          label.setAttribute('x', box.x + 12 + label.getBBox().width / 2);
        }
      }
      const bounds = label.getBBox();
      if (!bounds.width) return;
      const backdrop = shape('rect', {x: bounds.x - 5, y: bounds.y - 1, width: bounds.width + 10,
                                      height: bounds.height + 2, fill: c.group, stroke: 'none', rx: 4});
      const overlay = shape('g', {class: 'maki-group-title'});
      if (group.hasAttribute('transform')) overlay.setAttribute('transform', group.getAttribute('transform'));
      if (label.hasAttribute('transform')) backdrop.setAttribute('transform', label.getAttribute('transform'));
      overlay.append(backdrop, label);
      const layer = group.parentElement;
      (layer.matches('.clusters') ? layer.parentElement : layer).append(overlay);
    });
  }

  function isBox(poly) {
    const pts = Array.from(poly.points);
    return pts.length >= 4 && pts.length <= 5 &&
      new Set(pts.map(p => p.x)).size === 2 && new Set(pts.map(p => p.y)).size === 2;
  }

  function finishGraphviz(svg, c) {
    svg.querySelectorAll('g.node > polygon').forEach(poly => {
      if (!isBox(poly)) return;
      const {x, y, width, height} = poly.getBBox();
      poly.replaceWith(shape('rect', {x, y, width, height, rx: 8, fill: c.card,
                                       stroke: c.accent, 'stroke-width': 1.5}));
    });
    // A vertical DOT label is placed to the right of its edge. Center it when
    // there is space, keeping the label off neighboring branches.
    const obstacles = Array.from(svg.querySelectorAll('g.node'), node => node.getBBox());
    svg.querySelectorAll('g.edge').forEach(edge => {
      const path = edge.querySelector('path');
      const text = edge.querySelector('text');
      const pill = edge.querySelector('rect');
      if (!path || !text || !pill || edge.querySelectorAll('text').length !== 1) return;
      const bounds = path.getBBox();
      if (bounds.height < bounds.width) return;
      const box = pill.getBBox();
      const mid = path.getPointAtLength(path.getTotalLength() / 2);
      if (Math.abs(mid.y - box.y - box.height/2) > 12 || Math.abs(mid.x - box.x - box.width/2) > box.width/2) return;
      const left = mid.x - box.width/2;
      if (obstacles.some(o => o.x < left + box.width + 4 && o.x + o.width > left - 4 &&
                            o.y < box.y + box.height && o.y + o.height > box.y)) return;
      attrs(pill, {x: left});
      attrs(text, {x: mid.x});
    });
    // Leave cylinders and non-rectangular shapes intact.
    svg.querySelectorAll('g.node > path').forEach(path => {
      const d = path.getAttribute('d') || '';
      // Viz uses eight cubic segments: alternating straight sides and arcs.
      if (!/^M[^A-Z]+C[^A-Z]+$/.test(d)) return;
      const pts = d.slice(1).split(/[C ]+/).map(pair => pair.split(',').map(Number));
      if (pts.length !== 25 || ![0, 6, 12, 18].every(i =>
          pts[i][0] === pts[i+3][0] || pts[i][1] === pts[i+3][1])) return;
      const {x, y, width, height} = path.getBBox();
      path.replaceWith(shape('rect', {x, y, width, height, rx: 8, fill: c.card,
                                       stroke: c.accent, 'stroke-width': 1.5}));
    });
  }

  function classHeaders(svg, c) {
    svg.querySelectorAll('.node rect.outer').forEach(box => {
      const divider = box.parentElement.querySelector('line.divider');
      if (!divider) return;
      const {x, y, width} = box.getBBox();
      const bottom = Number(divider.getAttribute('y1'));
      box.after(shape('path', {
        d: `M${x+1} ${bottom} V${y+8} q0 -7 7 -7 h${width-16} q7 0 7 7 V${bottom}Z`,
        style: `fill:${c.title};stroke:none`
      }));
    });
  }

  function finishMermaid(svg, c) {
    svg.querySelectorAll('.node > rect, rect.actor, .cluster > rect').forEach(rect => attrs(rect, {rx: 8, ry: 8}));
    svg.querySelectorAll('.flowchart-link, .messageLine0, .messageLine1, path.transition, path.relation, .relationshipLine').forEach(line => {
      line.style.stroke = c.line;
      line.style.strokeWidth = line.matches('.relationshipLine') ? '1px' : '1.5px';
      line.style.strokeLinecap = 'round';
    });
    svg.querySelectorAll('marker').forEach(marker => {
      if (/pointEnd|arrowhead|filled-head|barb|dependencyEnd/i.test(marker.id)) {
        attrs(marker, {viewBox: '0 0 9 8', refX: 8.5, refY: 4, markerUnits: 'userSpaceOnUse', markerWidth: 9, markerHeight: 8});
        marker.innerHTML = `<path d="M0 0.5 L8.5 4 L0 7.5 Z" style="fill:${c.line};stroke:none"/>`;
      }
    });
    svg.querySelectorAll('line[id^="actor"]').forEach(line => {
      line.style.stroke = c.border;
      line.style.strokeDasharray = '4 4';
    });
    svg.querySelectorAll('text.actor, .messageText, .loopText, .labelText, .sequenceNumber').forEach(text => {
      const actor = text.matches('.actor');
      const number = text.matches('.sequenceNumber');
      attrs(text, {'font-family': font});
      text.style.fontSize = number ? '10px' : actor ? '14px' : '13px';
      text.style.fontWeight = actor || number ? '600' : '500';
    });
    svg.querySelectorAll('marker[id="sequencenumber"] circle').forEach(circle => {
      attrs(circle, {fill: c.pill, stroke: c.line, r: 9});
      circle.parentElement.setAttribute('markerUnits', 'userSpaceOnUse');
    });
    svg.querySelectorAll('.relationshipLabelBox').forEach(rect => {
      attrs(rect, {x: +rect.getAttribute('x') - 8, width: +rect.getAttribute('width') + 16,
                   y: +rect.getAttribute('y') - 3, height: +rect.getAttribute('height') + 6, rx: 7});
    });
    svg.querySelectorAll('rect.entityBox').forEach((box, index) => {
      const id = svg.id + '-entity-' + index;
      const clip = shape('clipPath', {id});
      const border = shape('rect', {x: box.x.baseVal.value, y: box.y.baseVal.value,
        width: box.width.baseVal.value, height: box.height.baseVal.value, rx: 8, fill: 'none'});
      clip.append(border.cloneNode());
      svg.append(clip);
      attrs(border, {stroke: c.accent, 'stroke-width': 2.5});
      box.parentElement.setAttribute('clip-path', 'url(#' + id + ')');
      box.parentElement.append(border);
    });
    if (svg.querySelector('.entityBox')) {
      svg.querySelectorAll('marker path, marker circle').forEach(shape => {
        shape.style.stroke = c.line;
        if (shape.matches('circle')) shape.style.fill = c.canvas;
      });
    }
    svg.querySelectorAll('.nodeLabel > br').forEach(br => {
      const line = document.createElement('span');
      line.style.cssText = `font-size:13px;font-weight:400;color:${c.secondary}`;
      while (br.nextSibling && br.nextSibling.nodeName !== 'BR') line.append(br.nextSibling);
      br.after(line);
    });
    if (svg.matches('[aria-roledescription=gantt]')) svg.querySelectorAll('.grid').forEach(spaceTicks);
    svg.querySelectorAll('.legend rect').forEach(r => attrs(r, {rx: 4, ry: 4}));
  }

  // Recolor only PlantUML's default inks and fills. Keep user-defined colors and UML symbols.
  function finishPlantUML(svg, c) {
    // HTML parsing turns PlantUML's processing instructions into comments. Encoded
    // source can contain "--", which makes those comments invalid in standalone XML.
    const comments = document.createTreeWalker(svg, NodeFilter.SHOW_COMMENT);
    const metadata = [];
    while (comments.nextNode()) {
      if (comments.currentNode.data.startsWith('?plantuml')) metadata.push(comments.currentNode);
    }
    metadata.forEach(node => node.remove());
    if (svg.style.backgroundColor === 'rgb(255, 255, 255)') svg.style.background = 'transparent';
    svg.querySelectorAll('text, rect, path, line, polygon, ellipse, circle').forEach(el => {
      const fill = (el.getAttribute('fill') || '').toLowerCase();
      const node = el.closest('.entity, .participant');
      const group = el.closest('.cluster');
      if (el.matches('text')) {
        if (!fill || ['#000', '#000000', '#181818'].includes(fill)) el.setAttribute('fill', c.text);
        attrs(el, {'font-family': font, 'font-weight': node || group ? 600 : 500});
        return;
      }
      if (['#f1f1f1', '#e2e2f0', '#fefece'].includes(fill)) el.setAttribute('fill', c.card);
      if (fill === '#181818') el.setAttribute('fill', c.line);
      if (group && fill === 'none' && el.matches('path')) el.setAttribute('fill', c.group);
      if (['rgb(24, 24, 24)', 'rgb(0, 0, 0)'].includes(el.style.stroke) || el.getAttribute('stroke') === '#181818') {
        el.style.stroke = group || el.closest('.participant-lifeline') ? c.border : node ? c.accent : c.line;
        el.style.strokeWidth = el.matches('line') || group ? '1px' : '1.5px';
        if (node && el.matches('rect[rx]')) attrs(el, {rx: 8, ry: 8});
      }
    });
  }

  function finish(svg, engine, dark) {
    if (!svg) return;
    const box = svg.viewBox.baseVal;
    if (box.width && box.height) {
      svg.style.removeProperty('max-width');
      svg.style.removeProperty('width');
      svg.style.removeProperty('height');
      attrs(svg, {width: box.width, height: box.height});
    }
    const c = colors(dark);
    if (engine === 'plantuml') return finishPlantUML(svg, c);
    if (engine === 'mermaid') {
      finishMermaid(svg, c);
      classHeaders(svg, c);
    }
    if (engine === 'dot' || engine === 'graphviz') finishGraphviz(svg, c);
    groupTitles(svg, c);
  }

  return { colors, font, mono, measure, setOverrides, configureMermaid, finish };
})();
