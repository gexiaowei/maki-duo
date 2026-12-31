  // Localized UI strings (overridden by Swift via config.i18n)
  const DEFAULT_I18N = {
    lightboxTitle: 'Diagram Preview',
    close: 'Close',
    zoomOut: 'Zoom Out',
    zoomIn: 'Zoom In',
    fullscreen: 'Expand',
    source: 'Source',
    locate: 'Locate',
    aiEdit: 'AI Edit',
    aiEditTip: 'Modify this diagram with natural language',
    aiRepair: 'AI Repair',
    aiRepairTip: 'Automatically repair diagram syntax with AI',
    aiCandidateBanner: 'AI Live Preview (Not yet written to document)',
    copy: 'Copy',
    copied: 'Copied',
    addRow: '+ Row',
    addRowTip: 'Insert row below',
    delRow: '− Row',
    delRowTip: 'Delete current row',
    moveUpTip: 'Move row up',
    moveDownTip: 'Move row down',
    addCol: '+ Col',
    addColTip: 'Insert column right',
    colPrefix: 'Col ',
    delCol: '− Col',
    delColTip: 'Delete current column',
    alignLeft: 'L',
    alignLeftTip: 'Align column left',
    alignCenter: 'C',
    alignCenterTip: 'Align column center',
    alignRight: 'R',
    alignRightTip: 'Align column right',
    editModal: 'Table Editor',
    editModalTip: 'Edit this table in the visual editor',
    sourceTip: 'Jump to table source',
    markmapRoot: 'Architecture',
    plantumlRendering: 'Rendering PlantUML (Privacy mode: %@)...',
    diagramStalePrefix: 'Syntax incomplete (showing last valid diagram): ',
    diagramWaiting: 'Waiting for valid diagram syntax...',
    diagramSyntaxPrefix: 'Syntax hint: ',
    plantumlNotFound: 'Local plantuml command not found',
    invalidRegex: 'Invalid regular expression',
    editBlock: 'Edit',
    editBlockTip: 'Edit block Markdown (Double-click)',
    editDone: 'Done',
    editCancel: 'Cancel',
    appendBlockPlaceholder: 'Click or double-click here to add a new block...',
    newBlockTag: 'NEW BLOCK',
    editTextareaPlaceholder: 'Write Markdown here... (⌘↵ to save, Esc to cancel)'
  };

  function t(key) {
    return (currentConfig && currentConfig.i18n && currentConfig.i18n[key]) || DEFAULT_I18N[key] || key;
  }

  function applyStaticLocalizedLabels() {
    const lbTitle = document.getElementById('lb-title');
    if (lbTitle && !document.getElementById('maki-lightbox').classList.contains('open')) {
      lbTitle.textContent = t('lightboxTitle');
    }
    const lbClose = document.getElementById('lb-close-label');
    if (lbClose) lbClose.textContent = t('close');
    const zOut = document.getElementById('lb-zoom-out-btn');
    if (zOut) zOut.title = t('zoomOut');
    const zIn = document.getElementById('lb-zoom-in-btn');
    if (zIn) zIn.title = t('zoomIn');
    const appendLabel = document.getElementById('maki-append-label');
    if (appendLabel) appendLabel.textContent = t('appendBlockPlaceholder');
    const hoverBtn = document.getElementById('maki-block-hover-btn');
    if (hoverBtn) {
      hoverBtn.innerHTML = `${MAKI_ICONS.edit}<span>${escapeHTML(t('editBlock'))}</span>`;
      hoverBtn.title = t('editBlockTip');
      hoverBtn.setAttribute('aria-label', t('editBlockTip'));
    }
  }

  // Maki Duo "Optical Duotone" Vector Icon System (Indigo structure + Cyan-Teal optical accent, matching Nano Banana toolbar icons!)
  const MAKI_ICONS = {
    expand:   `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M6 2.5H3.5a1 1 0 0 0-1 1V6M13.5 10v2.5a1 1 0 0 1-1 1H10"/><path class="accent" d="M10 2.5h2.5a1 1 0 0 1 1 1V6M2.5 10v2.5a1 1 0 0 0 1 1H6"/></svg>`,
    image:    `<svg class="maki-ico" viewBox="0 0 16 16"><rect x="2.2" y="3" width="11.6" height="10" rx="2"/><circle class="accent" cx="10.3" cy="6.2" r="1.0"/><path class="accent" d="M2.6 11.4l3.2-3a.9.9 0 0 1 1.25 0l2.1 1.95 1.7-1.55a.9.9 0 0 1 1.25 0l1.3 1.25"/></svg>`,
    code:     `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M5.4 5.2L2.5 8l2.9 2.8M10.6 5.2L13.5 8l-2.9 2.8"/><path class="accent" d="M9.2 3.5L6.8 12.5"/></svg>`,
    locate:   `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M10.8 4.2h1.7a1 1 0 0 1 1 1v6.3a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1V5.2a1 1 0 0 1 1-1h1.7"/><path class="accent" d="M8 2.4v6.9M5.6 7l2.4 2.4L10.4 7"/></svg>`,
    ai:       `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M6.8 2.5C7 5.2 7.8 6 10.5 6.2 7.8 6.4 7 7.2 6.8 9.9 6.6 7.2 5.8 6.4 3.1 6.2 5.8 6 6.6 5.2 6.8 2.5z"/><path class="accent-fill" d="M12.2 8.8c.15 1.4.55 1.8 1.95 1.95-1.4.15-1.8.55-1.95 1.95-.15-1.4-.55-1.8-1.95-1.95 1.4-.15 1.8-.55 1.95-1.95z"/></svg>`,
    copy:     `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M10.8 5.2V3.8a1.6 1.6 0 0 0-1.6-1.6H3.8a1.6 1.6 0 0 0-1.6 1.6v5.4a1.6 1.6 0 0 0 1.6 1.6h1.4"/><rect class="accent-fill" x="5.3" y="5.3" width="8.2" height="8.2" rx="1.8"/></svg>`,
    file:     `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M9.5 2.2H4.4a1.4 1.4 0 0 0-1.4 1.4v8.8a1.4 1.4 0 0 0 1.4 1.4h7.2a1.4 1.4 0 0 0 1.4-1.4V5.7L9.5 2.2z"/><path class="accent-fill" d="M9.3 2.3v3.5h3.5z"/></svg>`,
    edit:     `<svg class="maki-ico" viewBox="0 0 16 16"><path d="M11.2 2.4l2.4 2.4-7.8 7.8-3 .6.6-3 7.8-7.8z"/><path class="accent" d="M9.7 3.9l2.4 2.4M2.8 13.4h10.4"/></svg>`,
    check:    `<svg class="maki-ico" viewBox="0 0 16 16"><path class="accent" d="M3.3 8.4l3.1 3.1 6.3-6.6"/></svg>`,
    info:     `<svg class="maki-ico" viewBox="0 0 16 16" style="stroke:currentColor"><circle cx="8" cy="8" r="5.8"/><path d="M8 7.4v3.7M8 5.1h.01"/></svg>`,
    tip:      `<svg class="maki-ico" viewBox="0 0 16 16" style="stroke:currentColor"><path d="M6.1 11.4h3.8M6.6 13.4h2.8M8 2.3a4.2 4.2 0 0 0-2.5 7.6c.45.35.7.85.7 1.4h3.6c0-.55.25-1.05.7-1.4A4.2 4.2 0 0 0 8 2.3z"/></svg>`,
    shield:   `<svg class="maki-ico" viewBox="0 0 16 16" style="stroke:currentColor"><path d="M8 2.1l4.8 1.8v3.7c0 3.1-2.1 5.3-4.8 6.3-2.7-1-4.8-3.2-4.8-6.3V3.9L8 2.1z"/><path d="M5.9 8.1l1.5 1.5 2.9-3"/></svg>`,
    warning:  `<svg class="maki-ico" viewBox="0 0 16 16" style="stroke:currentColor"><path d="M7.1 3.1L2.2 11.8a1 1 0 0 0 .87 1.5h9.86a1 1 0 0 0 .87-1.5L8.9 3.1a1 1 0 0 0-1.8 0z"/><path d="M8 6.4v3.1M8 11.4h.01"/></svg>`,
    caution:  `<svg class="maki-ico" viewBox="0 0 16 16" style="stroke:currentColor"><polygon points="5.4,2.2 10.6,2.2 13.8,5.4 13.8,10.6 10.6,13.8 5.4,13.8 2.2,10.6 2.2,5.4"/><path d="M8 5.3v3.5M8 10.9h.01"/></svg>`
  };

  const lastValidSVGCache = new Map();
  let vizInstancePromise = null;
  let currentConfig = {
    theme: 'typora',
    isDark: false,
    fontSize: 15,
    lineHeight: 1.68,
    maxWidth: 780,
    baseDir: '',
    enableKaTeX: true,
    enableMermaid: true,
    enableGraphviz: true,
    enableMarkmap: true,
    enableNomnoml: true,
    plantUMLMode: 'local_cli',
    plantUMLServer: '',
    enableTableInlineEdit: true,
    enableBlockInlineEdit: false
  };
  let renderSeq = 0;
  let diagramSlotSeq = 0;
  let lastRenderEnvKey = '';
  let activeInternalStamp = '';
  let currentSourceMarkdown = '';
  let currentSourceLines = [];
  let suppressUserScrollReportUntil = 0;
  let lastReportedPreviewLine = 1.0;
  let previewScrollRafPending = false;

  function mintInternalStamp() {
    if (window.crypto && window.crypto.getRandomValues) {
      const buf = new Uint32Array(2);
      window.crypto.getRandomValues(buf);
      return 'mk_' + buf[0].toString(36) + '_' + buf[1].toString(36);
    }
    return 'mk_' + Math.random().toString(36).slice(2) + '_' + Date.now().toString(36);
  }

  let postBridge = function(payload) {
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.makiBridge) {
      window.webkit.messageHandlers.makiBridge.postMessage(payload);
    }
  };

  function slugifyHeading(text, counts) {
    let s = text.toLowerCase().trim()
      .replace(/[^\w\u4e00-\u9fff\s-]/g, '')
      .replace(/[\s_-]+/g, '-')
      .replace(/^-+|-+$/g, '');
    if (!s) s = 'section';
    const c = counts[s] || 0;
    counts[s] = c + 1;
    return c === 0 ? s : (s + '-' + c);
  }

  function escapeHTML(s) {
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  // Configure markdown-it with source-line injection, ==highlight==, callouts, task-lists, local images, and diagram cards
  const md = window.markdownit({
    html: true,
    linkify: true,
    typographer: false
  });

  // Inline rule for `==highlight==` -> `<mark>highlight</mark>`
  md.inline.ruler.before('emphasis', 'maki_mark', function(state, silent) {
    const start = state.pos;
    if (state.src.charCodeAt(start) !== 0x3D || state.src.charCodeAt(start + 1) !== 0x3D) return false;
    const end = state.src.indexOf('==', start + 2);
    if (end < 0 || end === start + 2) return false;
    const inner = state.src.slice(start + 2, end);
    if (inner.includes('\n')) return false;
    if (!silent) {
      const openTok = state.push('mark_open', 'mark', 1);
      openTok.markup = '==';
      const textTok = state.push('text', '', 0);
      textTok.content = inner;
      const closeTok = state.push('mark_close', 'mark', -1);
      closeTok.markup = '==';
    }
    state.pos = end + 2;
    return true;
  });

  // Inject `data-line-start` and `data-line-end` on block tokens for accurate scroll sync
  function injectLineAttrs(tokens, idx, options, env, self) {
    const token = tokens[idx];
    if (token.map && token.level === 0) {
      token.attrSet('data-line-start', String(token.map[0] + 1));
      token.attrSet('data-line-end', String(token.map[1]));
    }
    return self.renderToken(tokens, idx, options);
  }
  ['paragraph_open', 'heading_open', 'blockquote_open', 'bullet_list_open', 'ordered_list_open', 'table_open', 'hr'].forEach(rule => {
    const orig = md.renderer.rules[rule] || injectLineAttrs;
    md.renderer.rules[rule] = function(tokens, idx, options, env, self) {
      const token = tokens[idx];
      if (token.map) {
        token.attrSet('data-line-start', String(token.map[0] + 1));
        token.attrSet('data-line-end', String(token.map[1]));
      }
      if (rule === 'heading_open') {
        const inlineTok = tokens[idx + 1];
        const title = inlineTok ? inlineTok.content : '';
        env.slugCounts = env.slugCounts || {};
        token.attrSet('id', slugifyHeading(title, env.slugCounts));
      }
      return orig(tokens, idx, options, env, self);
    };
  });

  // Attach exact raw Markdown cell source directly from markdown-it's own table parser
  // so untouched cells preserve 100% verbatim syntax (including escaped pipes, backticks, links, images, math)
  ['th_open', 'td_open'].forEach((ruleName) => {
    const orig = md.renderer.rules[ruleName] || ((tokens, idx, options, env, self) => self.renderToken(tokens, idx, options));
    md.renderer.rules[ruleName] = function(tokens, idx, options, env, self) {
      if (!document.documentElement.classList.contains('maki-export-clean')) {
        const nextTok = tokens[idx + 1];
        if (nextTok && nextTok.type === 'inline') {
          tokens[idx].attrSet('data-raw-md', (nextTok.content || '').replace(/\|/g, '\\|'));
          if (activeInternalStamp) {
            tokens[idx].attrSet('data-maki-internal', activeInternalStamp);
          }
        }
      }
      return orig(tokens, idx, options, env, self);
    };
  });

  // Rewrite local image URLs to `maki://local/?path=...&base=...`
  const defaultImageRule = md.renderer.rules.image || function(tokens, idx, options, env, self) {
    return self.renderToken(tokens, idx, options);
  };
  md.renderer.rules.image = function(tokens, idx, options, env, self) {
    const token = tokens[idx];
    const srcIdx = token.attrIndex('src');
    if (srcIdx >= 0) {
      const rawSrc = token.attrs[srcIdx][1] || '';
      if (!/^(https?:|data:|maki:)/i.test(rawSrc)) {
        // Defer distant local files in the live preview. Exports need every image for layout.
        if (!document.documentElement.classList.contains('maki-export-clean')) {
          token.attrSet('loading', 'lazy');
        }
        token.attrs[srcIdx][1] = 'maki://local/?path=' + encodeURIComponent(rawSrc) + '&base=' + encodeURIComponent(currentConfig.baseDir || '');
      }
    }
    return defaultImageRule(tokens, idx, options, env, self);
  };

  // Indented code blocks also carry source-line metadata for scroll sync & inline block editing
  const defaultCodeBlockRule = md.renderer.rules.code_block || function(tokens, idx, options, env, self) {
    return self.renderToken(tokens, idx, options);
  };
  md.renderer.rules.code_block = function(tokens, idx, options, env, self) {
    const token = tokens[idx];
    const html = defaultCodeBlockRule(tokens, idx, options, env, self);
    if (token.map && /^<pre\b/i.test(html)) {
      return html.replace(/^<pre\b/i, `<pre data-line-start="${token.map[0] + 1}" data-line-end="${token.map[1]}"`);
    }
    return html;
  };

  // Custom fence renderer: Diagram Engines vs Highlighted Engineering Code Blocks
  md.renderer.rules.fence = function(tokens, idx) {
    const token = tokens[idx];
    const rawInfo = (token.info || '').trim();
    const firstPart = rawInfo.split(/\s+/)[0] || '';
    const colonIdx = firstPart.indexOf(':');
    const lang = (colonIdx >= 0 ? firstPart.slice(0, colonIdx) : firstPart).toLowerCase();
    const filePath = colonIdx >= 0 ? firstPart.slice(colonIdx + 1) : '';
    const startLine = token.map ? (token.map[0] + 1) : 1;
    const endLine = token.map ? token.map[1] : (startLine + 1);
    const code = token.content;

    const diagramMap = {
      mermaid:  { enabled: currentConfig.enableMermaid,  label: 'MERMAID' },
      dot:      { enabled: currentConfig.enableGraphviz, label: 'GRAPHVIZ · DOT' },
      graphviz: { enabled: currentConfig.enableGraphviz, label: 'GRAPHVIZ · DOT' },
      nomnoml:  { enabled: currentConfig.enableNomnoml,  label: 'NOMNOML · UML' },
      markmap:  { enabled: currentConfig.enableMarkmap,  label: 'MARKMAP · MINDMAP' },
      plantuml: { enabled: true,                         label: 'PLANTUML' },
      puml:     { enabled: true,                         label: 'PLANTUML' }
    };

    const stampAttr = activeInternalStamp ? ` data-maki-internal="${activeInternalStamp}"` : '';

    if (diagramMap[lang] && diagramMap[lang].enabled) {
      diagramSlotSeq += 1;
      const slotId = 'diag-s' + diagramSlotSeq;
      const encoded = encodeURIComponent(code);
      const labelEsc = escapeHTML(diagramMap[lang].label);
      return `
        <div class="maki-diagram-card"${stampAttr} id="card-${slotId}" data-line-start="${startLine}" data-line-end="${endLine}" data-engine="${lang}" data-slot="${slotId}" data-code="${encoded}">
          <div class="maki-diagram-bar">
            <span class="maki-engine-tag"><span class="maki-dot" id="dot-${slotId}"></span>${labelEsc}</span>
            <div class="maki-diagram-actions">
              <button type="button" class="maki-mini-btn" data-maki-action="lightbox" data-slot="${slotId}" data-label="${labelEsc}">${MAKI_ICONS.expand}<span>${escapeHTML(t('fullscreen'))}</span></button>
              <button type="button" class="maki-mini-btn" data-maki-action="copy-png" data-slot="${slotId}">${MAKI_ICONS.image}<span>PNG</span></button>
              <button type="button" class="maki-mini-btn" data-maki-action="copy-svg" data-slot="${slotId}">${MAKI_ICONS.code}<span>SVG</span></button>
              <button type="button" class="maki-mini-btn maki-ai-btn" data-maki-action="ai-diagram-edit" title="${escapeHTML(t('aiEditTip'))}">${MAKI_ICONS.ai}<span>${escapeHTML(t('aiEdit'))}</span></button>
              <button type="button" class="maki-mini-btn maki-inline-edit-btn" data-maki-action="edit-block" title="${escapeHTML(t('editBlockTip'))}">${MAKI_ICONS.edit}<span>${escapeHTML(t('editBlock'))}</span></button>
              <button type="button" class="maki-mini-btn" data-maki-action="jump-line" data-line="${startLine}">${MAKI_ICONS.locate}<span>${escapeHTML(t('source'))}</span></button>
            </div>
          </div>
          <div class="maki-diagram-stage" id="stage-${slotId}" data-maki-dblaction="lightbox" data-slot="${slotId}" data-label="${labelEsc}"></div>
          <div class="maki-syntax-banner" id="err-${slotId}">
            <span style="display:inline-flex;align-items:center;gap:6px;">${MAKI_ICONS.warning}<span id="errmsg-${slotId}"></span></span>
            <div style="display:inline-flex;align-items:center;gap:6px;flex-shrink:0;">
              <button type="button" class="maki-mini-btn maki-ai-btn" data-maki-action="ai-diagram-repair" title="${escapeHTML(t('aiRepairTip'))}">${MAKI_ICONS.ai}<span>${escapeHTML(t('aiRepair'))}</span></button>
              <button type="button" class="maki-mini-btn maki-inline-edit-btn" data-maki-action="edit-block" title="${escapeHTML(t('editBlockTip'))}">${MAKI_ICONS.edit}<span>${escapeHTML(t('editBlock'))}</span></button>
              <button type="button" class="maki-mini-btn" data-maki-action="jump-line" data-line="${startLine}">${MAKI_ICONS.locate}<span>${escapeHTML(t('locate'))}</span></button>
            </div>
          </div>
        </div>`;
    }

    // Highlighted code card with diff line coloring & filepath badge
    let highlighted = '';
    if (lang === 'diff') {
      highlighted = code.split('\n').map((l, i, arr) => {
        if (i === arr.length - 1 && l === '') return '';
        const esc = escapeHTML(l);
        if (l.startsWith('+')) return `<span class="diff-add-line">${esc}</span>`;
        if (l.startsWith('-')) return `<span class="diff-del-line">${esc}</span>`;
        return esc + '\n';
      }).join('');
    } else if (window.hljs && lang && hljs.getLanguage(lang)) {
      highlighted = hljs.highlight(code, { language: lang, ignoreIllegals: true }).value;
    } else if (window.hljs) {
      highlighted = hljs.highlightAuto(code).value;
    } else {
      highlighted = escapeHTML(code);
    }

    const langDisplay = (lang || 'text').toUpperCase();
    const pathChip = filePath ? `<span class="maki-filepath">${MAKI_ICONS.file}<span>${escapeHTML(filePath)}</span></span>` : '';
    const encodedRaw = encodeURIComponent(code);

    return `
      <div class="maki-code-card"${stampAttr} data-line-start="${startLine}" data-line-end="${endLine}">
        <div class="maki-code-header">
          <span class="maki-code-lang">${escapeHTML(langDisplay)} ${pathChip}</span>
          <div class="maki-diagram-actions">
            <button type="button" class="maki-mini-btn maki-inline-edit-btn" data-maki-action="edit-block" title="${escapeHTML(t('editBlockTip'))}">${MAKI_ICONS.edit}<span>${escapeHTML(t('editBlock'))}</span></button>
            <button type="button" class="maki-mini-btn" data-maki-action="copy-code" data-raw="${encodedRaw}">${MAKI_ICONS.copy}<span>${escapeHTML(t('copy'))}</span></button>
          </div>
        </div>
        <pre><code class="hljs">${highlighted}</code></pre>
      </div>`;
  };

  function restoreImageDestinationFromPreviewSrc(src) {
    if (!src) return '';
    if (src.startsWith('maki://local/')) {
      try {
        const u = new URL(src);
        const p = u.searchParams.get('path');
        if (p) return p;
      } catch (_) {}
    }
    return src;
  }

  function escapeTableCellPipes(text) {
    return text.replace(/\|/g, '\\|');
  }

  function serializeInlineNodeToMarkdown(node) {
    if (!node) return '';
    if (node.nodeType === Node.TEXT_NODE) {
      return escapeTableCellPipes((node.nodeValue || '').replace(/\r?\n/g, '<br>'));
    }
    if (node.nodeType !== Node.ELEMENT_NODE) return '';

    const el = node;
    const tag = el.tagName.toUpperCase();

    if (el.classList && el.classList.contains('katex')) {
      const ann = el.querySelector('annotation[encoding="application/x-tex"]');
      if (ann && ann.textContent) {
        return '$' + escapeTableCellPipes(ann.textContent.trim()) + '$';
      }
    }

    if (tag === 'BR') return '<br>';

    if (tag === 'IMG') {
      const alt = escapeTableCellPipes((el.getAttribute('alt') || '').replace(/\]/g, '\\]'));
      const rawSrc = el.getAttribute('src') || '';
      const dest = escapeTableCellPipes(restoreImageDestinationFromPreviewSrc(rawSrc));
      const title = el.getAttribute('title');
      const titlePart = title ? ' "' + title.replace(/"/g, '\\"') + '"' : '';
      return '![' + alt + '](' + dest + titlePart + ')';
    }

    if (tag === 'CODE') {
      const raw = escapeTableCellPipes(el.textContent || '');
      const fence = raw.includes('`') ? '``' : '`';
      const pad = (raw.startsWith('`') || raw.endsWith('`')) ? ' ' : '';
      return fence + pad + raw + pad + fence;
    }

    const inner = Array.from(el.childNodes).map(serializeInlineNodeToMarkdown).join('');

    if (tag === 'MARK') {
      if (el.classList && el.classList.contains('maki-find-mark')) {
        return inner;
      }
      return inner ? '==' + inner + '==' : '';
    }
    if (tag === 'STRONG' || tag === 'B') return inner ? '**' + inner + '**' : '';
    if (tag === 'EM' || tag === 'I') return inner ? '*' + inner + '*' : '';
    if (tag === 'DEL' || tag === 'S' || tag === 'STRIKE') return inner ? '~~' + inner + '~~' : '';
    if (tag === 'U') return inner ? '<u>' + inner + '</u>' : '';
    if (tag === 'A') {
      const href = escapeTableCellPipes(el.getAttribute('href') || '');
      const title = el.getAttribute('title');
      const titlePart = title ? ' "' + title.replace(/"/g, '\\"') + '"' : '';
      return '[' + inner + '](' + href + titlePart + ')';
    }
    if (tag === 'DIV' || tag === 'P') {
      return inner;
    }
    return inner;
  }

  function serializeTableCellToMarkdown(cell) {
    if (cell.dataset && cell.dataset.dirty !== 'true' && typeof cell.dataset.rawMd === 'string') {
      return cell.dataset.rawMd;
    }
    const parts = [];
    Array.from(cell.childNodes).forEach((child, idx) => {
      if (child.nodeType === Node.ELEMENT_NODE && (child.tagName === 'DIV' || child.tagName === 'P') && idx > 0) {
        parts.push('<br>' + serializeInlineNodeToMarkdown(child));
      } else {
        parts.push(serializeInlineNodeToMarkdown(child));
      }
    });
    return parts.join('')
      .replace(/(?:<br>)+$/i, '')
      .trim();
  }

  function serializeHTMLTableToMarkdown(tbl) {
    const theadRow = tbl.querySelector('thead tr');
    const bodyRows = Array.from(tbl.querySelectorAll('tbody tr'));
    const headerCells = theadRow ? Array.from(theadRow.children) : [];
    if (headerCells.length === 0) return null;

    const cleanCell = (el) => serializeTableCellToMarkdown(el);

    const getAlign = (el) => {
      const styleAlign = (el.style && el.style.textAlign || '').toLowerCase();
      const attrAlign = (el.getAttribute('align') || '').toLowerCase();
      const a = styleAlign || attrAlign;
      if (a === 'center') return 'center';
      if (a === 'right') return 'right';
      return 'left';
    };

    const colCount = headerCells.length;
    const headers = headerCells.map(cleanCell);
    const aligns = headerCells.map(getAlign);
    const sep = aligns.map(a => a === 'center' ? ':---:' : (a === 'right' ? '---:' : '---'));

    const lines = [
      '| ' + headers.join(' | ') + ' |',
      '| ' + sep.join(' | ') + ' |'
    ];

    if (bodyRows.length === 0) {
      lines.push('| ' + Array(colCount).fill('').join(' | ') + ' |');
    } else {
      bodyRows.forEach(tr => {
        const tds = Array.from(tr.children);
        const vals = [];
        for (let c = 0; c < colCount; c++) {
          vals.push(c < tds.length ? cleanCell(tds[c]) : '');
        }
        lines.push('| ' + vals.join(' | ') + ' |');
      });
    }
    return lines.join('\n');
  }

  function enhanceInteractiveTable(wrap, tbl) {
    if (currentConfig.isAICandidatePreview || !currentConfig.enableTableInlineEdit || document.documentElement.classList.contains('maki-export-clean')) {
      return;
    }
    const readStartLine = () => parseInt(wrap.dataset.lineStart || tbl.dataset.lineStart || '0', 10);
    const readEndLine = () => parseInt(wrap.dataset.lineEnd || tbl.dataset.lineEnd || '0', 10);
    if (!readStartLine() || !readEndLine()) return;

    const state = wrap._makiTableState || { activeRowIdx: 0, activeColIdx: 0, pendingFocus: null };
    wrap._makiTableState = state; // activeRowIdx: -1 = header, >=0 = tbody row index

    const focusAndRevealCell = (targetCell) => {
      if (!targetCell) return;
      targetCell.focus({ preventScroll: true });
      if (targetCell.scrollIntoView) {
        targetCell.scrollIntoView({ block: 'nearest', inline: 'nearest' });
      }
    };

    const commitTable = () => {
      const sLine = readStartLine();
      const eLine = readEndLine();
      if (!sLine || !eLine) return;
      const mdTable = serializeHTMLTableToMarkdown(tbl);
      if (mdTable) {
        tbl.querySelectorAll('th, td').forEach((cell) => {
          if (cell.dataset.dirty === 'true') {
            cell.dataset.rawMd = serializeTableCellToMarkdown(cell);
            cell.dataset.dirty = 'false';
          }
        });
        postBridge({
          type: 'updateTable',
          startLine: sLine,
          endLine: eLine,
          markdown: mdTable
        });
      }
    };

    const bindEditableCell = (cell) => {
      cell.setAttribute('contenteditable', 'true');
      cell.setAttribute('spellcheck', 'false');
      if (cell.dataset.dirty === undefined) {
        cell.dataset.dirty = 'false';
      }

      const activateCell = () => {
        const tr = cell.parentElement;
        const tbody = tbl.querySelector('tbody');
        state.activeColIdx = Array.from(tr.children).indexOf(cell);
        if (tr.parentElement && tr.parentElement.tagName === 'THEAD') {
          state.activeRowIdx = -1;
        } else if (tbody) {
          state.activeRowIdx = Array.from(tbody.children).indexOf(tr);
        }
        updateAlignButtons();
      };
      cell.addEventListener('mousedown', activateCell);
      cell.addEventListener('click', activateCell);
      cell.addEventListener('focus', () => {
        activateCell();
        notifyInlineEditState(true);
      });

      cell.addEventListener('input', () => {
        cell.dataset.dirty = 'true';
      });

      cell.addEventListener('blur', () => {
        notifyInlineEditState(false);
        if (cell.dataset.dirty === 'true') {
          commitTable();
        }
      });

      cell.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' && !e.shiftKey) {
          e.preventDefault();
          cell.blur();
          return;
        }
        if (e.key === 'Tab') {
          e.preventDefault();
          const allCells = Array.from(tbl.querySelectorAll('thead th, tbody td'));
          const idx = allCells.indexOf(cell);
          if (e.shiftKey) {
            if (idx > 0) focusAndRevealCell(allCells[idx - 1]);
          } else if (idx >= 0 && idx + 1 < allCells.length) {
            focusAndRevealCell(allCells[idx + 1]);
          } else {
            appendRowAndFocus();
          }
        }
      });
    };

    const appendRowAndFocus = () => {
      let tbody = tbl.querySelector('tbody');
      if (!tbody) {
        tbody = document.createElement('tbody');
        tbl.appendChild(tbody);
      }
      const cols = tbl.querySelectorAll('thead th').length || 1;
      const tr = document.createElement('tr');
      for (let c = 0; c < cols; c++) {
        const td = document.createElement('td');
        const headCell = tbl.querySelectorAll('thead th')[c];
        if (headCell && headCell.style.textAlign) td.style.textAlign = headCell.style.textAlign;
        bindEditableCell(td);
        tr.appendChild(td);
      }
      tbody.appendChild(tr);
      const newRowIdx = tbody.children.length - 1;
      state.activeRowIdx = newRowIdx;
      state.activeColIdx = 0;
      state.pendingFocus = { row: newRowIdx, col: 0 };
      commitTable();
      focusAndRevealCell(tr.firstElementChild);
    };

    tbl.querySelectorAll('th, td').forEach(bindEditableCell);

    const toolbar = document.createElement('div');
    toolbar.className = 'maki-table-toolbar';

    const leftGroup = document.createElement('div');
    leftGroup.className = 'maki-table-toolbar-group';

    const rightGroup = document.createElement('div');
    rightGroup.className = 'maki-table-toolbar-group';

    const mkBtn = (label, title, onClick) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'maki-table-btn';
      b.textContent = label;
      b.title = title;
      b.addEventListener('mousedown', (e) => e.preventDefault());
      b.addEventListener('click', (e) => {
        if (!e.isTrusted) return;
        onClick(e);
      });
      return b;
    };

    const mkSep = () => {
      const s = document.createElement('span');
      s.className = 'maki-table-sep';
      return s;
    };

    leftGroup.appendChild(mkBtn(t('addRow'), t('addRowTip'), () => {
      let tbody = tbl.querySelector('tbody');
      if (!tbody) {
        tbody = document.createElement('tbody');
        tbl.appendChild(tbody);
      }
      const cols = tbl.querySelectorAll('thead th').length || 1;
      const tr = document.createElement('tr');
      for (let c = 0; c < cols; c++) {
        const td = document.createElement('td');
        const headCell = tbl.querySelectorAll('thead th')[c];
        if (headCell && headCell.style.textAlign) td.style.textAlign = headCell.style.textAlign;
        bindEditableCell(td);
        tr.appendChild(td);
      }
      const rows = Array.from(tbody.children);
      const insertPos = state.activeRowIdx >= 0 && state.activeRowIdx < rows.length ? state.activeRowIdx + 1 : rows.length;
      tbody.insertBefore(tr, rows[insertPos] || null);
      state.activeRowIdx = insertPos;
      commitTable();
    }));

    leftGroup.appendChild(mkBtn(t('delRow'), t('delRowTip'), () => {
      const tbody = tbl.querySelector('tbody');
      if (!tbody || tbody.children.length <= 1) return;
      const targetIdx = (state.activeRowIdx >= 0 && state.activeRowIdx < tbody.children.length) ? state.activeRowIdx : tbody.children.length - 1;
      tbody.removeChild(tbody.children[targetIdx]);
      state.activeRowIdx = Math.max(0, targetIdx - 1);
      commitTable();
    }));

    leftGroup.appendChild(mkBtn('↑', t('moveUpTip'), () => {
      const tbody = tbl.querySelector('tbody');
      if (!tbody || state.activeRowIdx <= 0 || state.activeRowIdx >= tbody.children.length) return;
      const row = tbody.children[state.activeRowIdx];
      tbody.insertBefore(row, tbody.children[state.activeRowIdx - 1]);
      state.activeRowIdx -= 1;
      commitTable();
    }));

    leftGroup.appendChild(mkBtn('↓', t('moveDownTip'), () => {
      const tbody = tbl.querySelector('tbody');
      if (!tbody || state.activeRowIdx < 0 || state.activeRowIdx >= tbody.children.length - 1) return;
      const row = tbody.children[state.activeRowIdx];
      tbody.insertBefore(row, tbody.children[state.activeRowIdx + 2] || null);
      state.activeRowIdx += 1;
      commitTable();
    }));

    leftGroup.appendChild(mkSep());

    leftGroup.appendChild(mkBtn(t('addCol'), t('addColTip'), () => {
      const headTr = tbl.querySelector('thead tr');
      if (!headTr) return;
      const insertCol = Math.min(headTr.children.length, Math.max(0, state.activeColIdx) + 1);
      const th = document.createElement('th');
      th.textContent = t('colPrefix') + (headTr.children.length + 1);
      bindEditableCell(th);
      headTr.insertBefore(th, headTr.children[insertCol] || null);
      tbl.querySelectorAll('tbody tr').forEach(tr => {
        const td = document.createElement('td');
        bindEditableCell(td);
        tr.insertBefore(td, tr.children[insertCol] || null);
      });
      state.activeColIdx = insertCol;
      updateAlignButtons();
      commitTable();
    }));

    leftGroup.appendChild(mkBtn(t('delCol'), t('delColTip'), () => {
      const headTr = tbl.querySelector('thead tr');
      if (!headTr || headTr.children.length <= 1) return;
      const targetCol = Math.min(headTr.children.length - 1, Math.max(0, state.activeColIdx));
      headTr.removeChild(headTr.children[targetCol]);
      tbl.querySelectorAll('tbody tr').forEach(tr => {
        if (targetCol < tr.children.length) tr.removeChild(tr.children[targetCol]);
      });
      state.activeColIdx = Math.max(0, targetCol - 1);
      updateAlignButtons();
      commitTable();
    }));

    leftGroup.appendChild(mkSep());

    const setColAlign = (align) => {
      const headTr = tbl.querySelector('thead tr');
      if (!headTr) return;
      const col = Math.min(headTr.children.length - 1, Math.max(0, state.activeColIdx));
      if (headTr.children[col]) headTr.children[col].style.textAlign = align;
      tbl.querySelectorAll('tbody tr').forEach(tr => {
        if (tr.children[col]) tr.children[col].style.textAlign = align;
      });
      updateAlignButtons();
      commitTable();
    };

    const alignLeftBtn = mkBtn(t('alignLeft'), t('alignLeftTip'), () => setColAlign('left'));
    const alignCenterBtn = mkBtn(t('alignCenter'), t('alignCenterTip'), () => setColAlign('center'));
    const alignRightBtn = mkBtn(t('alignRight'), t('alignRightTip'), () => setColAlign('right'));

    const updateAlignButtons = () => {
      const headTr = tbl.querySelector('thead tr');
      if (!headTr) return;
      const col = Math.min(headTr.children.length - 1, Math.max(0, state.activeColIdx));
      const cell = headTr.children[col];
      const cur = (cell && (cell.style.textAlign || cell.getAttribute('align')) || 'left').toLowerCase();
      alignLeftBtn.classList.toggle('active', cur !== 'center' && cur !== 'right');
      alignCenterBtn.classList.toggle('active', cur === 'center');
      alignRightBtn.classList.toggle('active', cur === 'right');
    };
    updateAlignButtons();
    wrap._makiApplyTableState = (priorState) => {
      if (!priorState) return;
      const tbody = tbl.querySelector('tbody');
      const headTr = tbl.querySelector('thead tr');
      const maxRow = tbody ? Math.max(0, tbody.children.length - 1) : 0;
      const maxCol = headTr ? Math.max(0, headTr.children.length - 1) : 0;
      state.activeRowIdx = priorState.activeRowIdx === -1 ? -1 : Math.min(maxRow, Math.max(0, priorState.activeRowIdx || 0));
      state.activeColIdx = Math.min(maxCol, Math.max(0, priorState.activeColIdx || 0));
      state.pendingFocus = null;
      updateAlignButtons();
      if (priorState.pendingFocus && tbody) {
        const focusRow = tbody.children[Math.min(maxRow, Math.max(0, priorState.pendingFocus.row || 0))];
        const focusCell = focusRow && focusRow.children[Math.min(maxCol, Math.max(0, priorState.pendingFocus.col || 0))];
        if (focusCell && focusCell.isConnected && focusCell.focus) {
          focusCell.focus({ preventScroll: true });
        }
      }
    };

    leftGroup.appendChild(alignLeftBtn);
    leftGroup.appendChild(alignCenterBtn);
    leftGroup.appendChild(alignRightBtn);

    rightGroup.appendChild(mkBtn(t('editModal'), t('editModalTip'), () => {
      const sLine = readStartLine();
      const eLine = readEndLine();
      if (sLine && eLine) {
        postBridge({ type: 'openTableEditor', startLine: sLine, endLine: eLine });
      }
    }));
    rightGroup.appendChild(mkBtn(t('source'), t('sourceTip'), () => {
      const sLine = readStartLine();
      if (sLine) jumpToSource(sLine);
    }));

    toolbar.appendChild(leftGroup);
    toolbar.appendChild(rightGroup);
    wrap.insertBefore(toolbar, tbl);
  }

  function upgradeCalloutsAndTaskLists(root) {
    // 0. Wrap every rendered `<table>` in `.maki-table-wrap` + attach interactive inline editor!
    root.querySelectorAll('table').forEach(tbl => {
      if (tbl.parentElement && tbl.parentElement.classList.contains('maki-table-wrap')) return;
      const wrap = document.createElement('div');
      wrap.className = 'maki-table-wrap';
      if (tbl._makiSig) wrap._makiSig = tbl._makiSig;
      if (tbl.dataset.lineStart) wrap.dataset.lineStart = tbl.dataset.lineStart;
      if (tbl.dataset.lineEnd) wrap.dataset.lineEnd = tbl.dataset.lineEnd;
      tbl.parentNode.insertBefore(wrap, tbl);
      wrap.appendChild(tbl);
      enhanceInteractiveTable(wrap, tbl);
    });

    // 1. GitHub 5-level Callouts `> [!NOTE]` etc. — Unified Monochrome Linear SVG Icons (No 3D Emojis!)
    const calloutSpecs = {
      NOTE:      { icon: MAKI_ICONS.info,    label: 'NOTE' },
      TIP:       { icon: MAKI_ICONS.tip,     label: 'TIP' },
      IMPORTANT: { icon: MAKI_ICONS.shield,  label: 'IMPORTANT' },
      WARNING:   { icon: MAKI_ICONS.warning, label: 'WARNING' },
      CAUTION:   { icon: MAKI_ICONS.caution, label: 'CAUTION' }
    };
    root.querySelectorAll('blockquote').forEach(bq => {
      const firstP = bq.querySelector('p');
      if (!firstP) return;
      const m = firstP.innerHTML.match(/^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*(?:<br\s*\/?>|\n)?/i);
      if (m) {
        const kind = m[1].toUpperCase();
        firstP.innerHTML = firstP.innerHTML.slice(m[0].length);
        const wrapper = document.createElement('div');
        wrapper.className = 'maki-callout ' + kind.toLowerCase();
        if (bq._makiSig) wrapper._makiSig = bq._makiSig;
        if (bq.dataset.lineStart) wrapper.dataset.lineStart = bq.dataset.lineStart;
        if (bq.dataset.lineEnd) wrapper.dataset.lineEnd = bq.dataset.lineEnd;
        const titleDiv = document.createElement('div');
        titleDiv.className = 'maki-callout-title';
        const spec = calloutSpecs[kind] || { icon: MAKI_ICONS.info, label: kind };
        titleDiv.innerHTML = `${spec.icon}<span>${spec.label}</span>`;
        wrapper.appendChild(titleDiv);
        while (bq.firstChild) wrapper.appendChild(bq.firstChild);
        bq.replaceWith(wrapper);
      }
    });

    // 2. Interactive Task List Checkboxes with accurate 1-based line mapping
    root.querySelectorAll('li').forEach(li => {
      const firstNode = li.firstChild;
      const pChild = (li.firstElementChild && li.firstElementChild.tagName === 'P') ? li.firstElementChild : null;
      const container = pChild || li;
      const txtNode = container.firstChild;
      if (txtNode && txtNode.nodeType === Node.TEXT_NODE) {
        const m = txtNode.nodeValue.match(/^\s*\[([ xX])\]\s+/);
        if (m) {
          li.classList.add('task-list-item');
          const checked = m[1].toLowerCase() === 'x';
          txtNode.nodeValue = txtNode.nodeValue.slice(m[0].length);
          const cb = document.createElement('input');
          cb.type = 'checkbox';
          cb.checked = checked;
          cb.disabled = !!currentConfig.isAICandidatePreview;
          // Compute exact source line of this `li` dynamically from parent list + sibling index
          const parentList = li.closest('ul, ol');
          const siblings = parentList ? Array.from(parentList.children) : [];
          const offsetIdx = Math.max(0, siblings.indexOf(li));
          cb.addEventListener('change', (e) => {
            if (!e.isTrusted || currentConfig.isAICandidatePreview) return;
            const curBase = (parentList && parentList.dataset.lineStart) ? parseInt(parentList.dataset.lineStart, 10) : 1;
            postBridge({ type: 'toggleCheckbox', line: curBase + offsetIdx });
          });
          container.insertBefore(cb, txtNode);
        }
      }
    });
  }

  // Shared geometric helper: builds canonical 8.4 x 7.0 flat-backed triangle arrowhead points `tip -> base`
  function canonicalTrianglePoints(tipX, tipY, dirX, dirY, length = 8.4, halfWidth = 3.5) {
    const mag = Math.hypot(dirX, dirY) || 1;
    const ux = dirX / mag;
    const uy = dirY / mag;
    const nx = -uy;
    const ny = ux;
    const bx = tipX - ux * length;
    const by = tipY - uy * length;
    const l1x = (bx + nx * halfWidth).toFixed(2);
    const l1y = (by + ny * halfWidth).toFixed(2);
    const l2x = (bx - nx * halfWidth).toFixed(2);
    const l2y = (by - ny * halfWidth).toFixed(2);
    return {
      baseX: bx,
      baseY: by,
      points: `${tipX.toFixed(2)},${tipY.toFixed(2)} ${l1x},${l1y} ${l2x},${l2y}`
    };
  }

  // Built-in Offline Markmap SVG Mindmap Renderer (100% unified with Mermaid / DOT / Nomnoml!)
  function renderOfflineMarkmapSVG(markdownSource, isDark) {
    const lines = markdownSource.split('\n').map(l => l.trimEnd()).filter(l => l.trim().length > 0);
    const root = { label: t('markmapRoot'), children: [] };
    const stack = [{ level: 0, node: root }];

    lines.forEach((raw, idx) => {
      let level = 1;
      let text = raw.trim();
      const hm = text.match(/^(#{1,6})\s+(.*)$/);
      if (hm) {
        level = hm[1].length;
        text = hm[2];
      } else {
        const indentSpaces = (raw.match(/^\s*/) || [''])[0].length;
        const bm = text.match(/^[-*+]\s+(.*)$/);
        if (bm) {
          text = bm[1];
          level = 3 + Math.floor(indentSpaces / 2);
        }
      }
      if (idx === 0 && level === 1) {
        root.label = text;
        stack.length = 0;
        stack.push({ level: 1, node: root });
        return;
      }
      const newNode = { label: text, children: [] };
      while (stack.length > 1 && stack[stack.length - 1].level >= level) {
        stack.pop();
      }
      stack[stack.length - 1].node.children.push(newNode);
      stack.push({ level, node: newNode });
    });

    const { text: fg, card: cardBg, title: rootBg, accent: primaryStroke,
            border: leafStroke, line: edgeColor } = DiagramTheme.colors(isDark);

    const colWidths = [];
    function measureTree(node, depth) {
      node.depth = depth;
      node.boxW = Math.max(96, DiagramTheme.measure(node.label, depth < 2 ? 14 : 13, depth < 2 ? 600 : 500) + 28);
      colWidths[depth] = Math.max(colWidths[depth] || 0, node.boxW);
      (node.children || []).forEach(c => measureTree(c, depth + 1));
    }
    measureTree(root, 0);

    const colGap = 46;
    const colX = [20];
    for (let d = 1; d < colWidths.length; d++) {
      colX[d] = colX[d - 1] + colWidths[d - 1] + colGap;
    }

    let leafCounter = 0;
    const rowH = 46;
    function assignLayout(node) {
      node.x = colX[node.depth];
      if (!node.children || node.children.length === 0) {
        node.y = 30 + leafCounter * rowH;
        leafCounter += 1;
      } else {
        node.children.forEach(c => assignLayout(c));
        node.y = (node.children[0].y + node.children[node.children.length - 1].y) / 2;
      }
    }
    assignLayout(root);

    const lastDepth = colWidths.length - 1;
    const width = colX[lastDepth] + colWidths[lastDepth] + 24;
    const height = Math.max(130, Math.max(1, leafCounter) * rowH + 24);
    let paths = '';
    let arrows = '';
    let nodes = '';

    function emit(node) {
      const boxH = node.depth === 0 ? 38 : 34;
      const stroke = node.depth <= 1 ? primaryStroke : leafStroke;
      const fill = node.depth === 0 ? rootBg : cardBg;
      const weight = node.depth <= 1 ? '600' : '500';
      const fSize = node.depth <= 1 ? '14' : '13';

      nodes += `<rect x="${node.x}" y="${node.y - boxH / 2}" width="${node.boxW}" height="${boxH}" rx="8" ry="8" fill="${fill}" stroke="${stroke}" stroke-width="1.5"/>
                <text x="${node.x + node.boxW / 2}" y="${node.y + 4.5}" text-anchor="middle" fill="${fg}" font-family='${DiagramTheme.font}' font-size="${fSize}" font-weight="${weight}">${escapeHTML(node.label)}</text>`;

      (node.children || []).forEach(child => {
        const x1 = node.x + node.boxW;
        const y1 = node.y;
        const tipX = child.x - 1;
        const tipY = child.y;
        const baseX = tipX - 8.2;
        const mx = (x1 + baseX) / 2;
        paths += `<path d="M ${x1} ${y1} C ${mx} ${y1}, ${mx} ${tipY}, ${baseX} ${tipY}" fill="none" stroke="${edgeColor}" stroke-width="1.5" stroke-linecap="round"/>`;
        const tri = canonicalTrianglePoints(tipX, tipY, 1, 0, 8.4, 3.5);
        arrows += `<polygon points="${tri.points}" fill="${edgeColor}"/>`;
        emit(child);
      });
    }
    emit(root);

    return `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${paths}${arrows}${nodes}</svg>`;
  }

  // Harmonize Graphviz DOT SVG DOM (1:1 px scale, rx=8 cards, edge pills, and canonical 8.4x7.0 triangle arrowheads!)
  function harmonizeGraphvizSVG(svgEl, isDark) {
    const { card: cardFill, accent: borderStroke, line: edgeColor, text: textFill,
            pill: pillFill, border: pillBorder } = DiagramTheme.colors(isDark);

    const bgPoly = svgEl.querySelector('g.graph > polygon');
    if (bgPoly) {
      bgPoly.setAttribute('fill', 'transparent');
      bgPoly.setAttribute('stroke', 'none');
    }

    svgEl.querySelectorAll('g.node').forEach(nodeG => {
      nodeG.querySelectorAll('path, ellipse, polygon').forEach(shape => {
        const curFill = (shape.getAttribute('fill') || '').toLowerCase();
        if (curFill !== 'none') shape.setAttribute('fill', cardFill);
        shape.setAttribute('stroke', borderStroke);
        shape.setAttribute('stroke-width', '1.5');
      });

      nodeG.querySelectorAll('text').forEach(t => {
        t.setAttribute('fill', textFill);
        t.setAttribute('font-family', DiagramTheme.font);
        t.setAttribute('font-size', '14px');
        t.setAttribute('font-weight', '600');
      });
    });

    // Keep edge markers aligned with the endpoint after changing their size.
    svgEl.querySelectorAll('g.edge').forEach(edgeG => {
      const edgePath = edgeG.querySelector('path');
      if (edgePath) {
        edgePath.setAttribute('stroke', edgeColor);
        edgePath.setAttribute('stroke-width', '1.5');
        edgePath.setAttribute('stroke-linecap', 'round');
        edgePath.setAttribute('stroke-linejoin', 'round');
      }

      edgeG.querySelectorAll('polygon').forEach(arrow => {
        const rawPts = (arrow.getAttribute('points') || '').trim().split(/\s+/).map(p => p.split(',').map(Number));
        // Deduplicate closing vertex if 4 points
        const pts = rawPts.length >= 4 && Math.hypot(rawPts[0][0] - rawPts[rawPts.length - 1][0], rawPts[0][1] - rawPts[rawPts.length - 1][1]) < 0.5
          ? rawPts.slice(0, 3)
          : rawPts;
        if (pts.length === 3) {
          // Shortest side is the narrow base; opposite vertex is the tip!
          const d01 = Math.hypot(pts[0][0] - pts[1][0], pts[0][1] - pts[1][1]);
          const d12 = Math.hypot(pts[1][0] - pts[2][0], pts[1][1] - pts[2][1]);
          const d20 = Math.hypot(pts[2][0] - pts[0][0], pts[2][1] - pts[0][1]);
          let tip, b1, b2;
          if (d01 <= d12 && d01 <= d20) { tip = pts[2]; b1 = pts[0]; b2 = pts[1]; }
          else if (d12 <= d01 && d12 <= d20) { tip = pts[0]; b1 = pts[1]; b2 = pts[2]; }
          else { tip = pts[1]; b1 = pts[2]; b2 = pts[0]; }

          const oldMidX = (b1[0] + b2[0]) / 2;
          const oldMidY = (b1[1] + b2[1]) / 2;
          const tri = canonicalTrianglePoints(tip[0], tip[1], tip[0] - oldMidX, tip[1] - oldMidY, 8.4, 3.5);
          arrow.setAttribute('points', tri.points);
          arrow.setAttribute('fill', edgeColor);
          arrow.setAttribute('stroke', 'none');

          // Extend edge spline endpoint smoothly to new triangle base so zero gap appears
          if (edgePath) {
            const d = edgePath.getAttribute('d') || '';
            edgePath.setAttribute('d', `${d} L ${tri.baseX.toFixed(2)},${tri.baseY.toFixed(2)}`);
          }
        } else {
          arrow.setAttribute('fill', edgeColor);
          arrow.setAttribute('stroke', 'none');
        }
      });

      // Pill-wrap Graphviz edge label text to match Mermaid's edge pills!
      edgeG.querySelectorAll('text').forEach(t => {
        const labelStr = (t.textContent || '').trim();
        if (!labelStr) return;
        t.setAttribute('fill', textFill);
        t.setAttribute('font-family', DiagramTheme.font);
        t.setAttribute('font-size', '12px');
        const tx = parseFloat(t.getAttribute('x') || '0');
        const ty = parseFloat(t.getAttribute('y') || '0');
        const pw = DiagramTheme.measure(labelStr, 12) + 16;
        const ph = 22;
        t.setAttribute('font-weight', '500');
        const anchor = t.getAttribute('text-anchor') || 'middle';
        const rx0 = anchor === 'middle' ? (tx - pw / 2) : (tx - 8);

        const pill = svgEl.ownerDocument.createElementNS('http://www.w3.org/2000/svg', 'rect');
        pill.setAttribute('x', rx0.toFixed(1));
        pill.setAttribute('y', (ty - 14.5).toFixed(1));
        pill.setAttribute('width', String(pw));
        pill.setAttribute('height', String(ph));
        pill.setAttribute('rx', '6');
        pill.setAttribute('ry', '6');
        pill.setAttribute('fill', pillFill);
        pill.setAttribute('stroke', pillBorder);
        pill.setAttribute('stroke-width', '1.1');
        t.parentNode.insertBefore(pill, t);
      });
    });

    return svgEl.outerHTML;
  }

  // Transform raw Nomnoml SVG into Maki Duo's unified rounded card + tinted header + SF Mono design system!
  function renderUnifiedNomnomlSVG(userCode, isDark, slotId) {
    const { card: cardFill, accent: primaryStroke, line: edgeColor, text: titleColor,
            border: dividerStroke, secondary: memberColor, title: headerBandFill } = DiagramTheme.colors(isDark);
    const directives = [
      '#lineWidth: 1.5',
      '#padding: 13',
      '#spacing: 58',
      '#leading: 1.55',
      '#fontSize: 12',
      '#arrowSize: 0.78',
      '#edges: rounded',
      '#bendSize: 0.28',
      '#background: transparent',
      '#stroke: ' + edgeColor,
      '#fill: ' + (isDark ? '#1e293b; #243044' : '#ffffff; #f8fafc')
    ].join('\n') + '\n';

    // Put defaults first so explicit user `#direction` etc. still work cleanly
    const rawSvg = window.nomnoml.renderSvg(directives + userCode)
      .replace(/\bviewbox=/i, 'viewBox=');

    const parser = new DOMParser();
    const doc = parser.parseFromString(rawSvg, 'image/svg+xml');
    const svg = doc.documentElement;

    const abstractFill = isDark ? '#1f2637' : '#fafcff';
    const abstractStroke = isDark ? '#a78bfa' : '#7c3aed';
    const abstractBandFill = isDark ? 'rgba(167, 139, 250, 0.14)' : 'rgba(124, 58, 237, 0.07)';
    const abstractTitleColor = isDark ? '#ddd6fe' : '#5b21b6';

    // 1. Unify relation lines & reshape Nomnoml's barbed arrowheads into canonical 8.4x7.0 triangles!
    let prevShaftPath = null;
    svg.querySelectorAll('path').forEach(p => {
      if (p.closest('g[data-name]')) return;
      const ownFill = (p.getAttribute('fill') || '').trim().toLowerCase();
      const parentFill = (p.parentElement && p.parentElement.getAttribute('fill') || '').trim().toLowerCase();

      if (ownFill === 'none') {
        p.setAttribute('stroke', edgeColor);
        p.setAttribute('stroke-width', '1.5');
        p.setAttribute('stroke-linecap', 'round');
        p.setAttribute('stroke-linejoin', 'round');
        prevShaftPath = p;
        return;
      }

      // Parse 4-point arrowhead `M x1 y1 L x2 y2 L x3 y3 L x4 y4 Z`
      const d = (p.getAttribute('d') || '').trim();
      const nums = (d.match(/-?\d+(?:\.\d+)?/g) || []).map(Number);
      const isHollow = (ownFill === '#ffffff' || ownFill === '#1e293b' || parentFill === '#ffffff' || parentFill === '#1e293b' || parentFill === '#243044' || parentFill === '#f8fafc');

      if (nums.length === 8 && /Z$/i.test(d)) {
        const shaftX = nums[2], shaftY = nums[3];
        const tipX = nums[6], tipY = nums[7];
        const tri = canonicalTrianglePoints(tipX, tipY, tipX - shaftX, tipY - shaftY, isHollow ? 9.2 : 8.4, isHollow ? 3.9 : 3.5);
        const poly = doc.createElementNS('http://www.w3.org/2000/svg', 'polygon');
        poly.setAttribute('points', tri.points);
        if (isHollow) {
          poly.setAttribute('fill', isDark ? '#22252e' : '#ffffff');
          poly.setAttribute('stroke', edgeColor);
          poly.setAttribute('stroke-width', '1.5');
          poly.setAttribute('stroke-linejoin', 'round');
        } else {
          poly.setAttribute('fill', edgeColor);
          poly.setAttribute('stroke', 'none');
        }
        if (prevShaftPath) {
          const sd = prevShaftPath.getAttribute('d') || '';
          prevShaftPath.setAttribute('d', `${sd} L ${tri.baseX.toFixed(2)} ${tri.baseY.toFixed(2)}`);
        }
        p.replaceWith(poly);
      } else if (isHollow) {
        p.setAttribute('fill', isDark ? '#22252e' : '#ffffff');
        p.setAttribute('stroke', edgeColor);
        p.setAttribute('stroke-width', '1.5');
      } else {
        p.setAttribute('fill', edgeColor);
        p.setAttribute('stroke', 'none');
      }
    });

    // 2. Style each UML Class / Component node group `<g data-name="...">`
    let clipSeq = 0;
    let defs = svg.querySelector('defs');
    if (!defs) {
      defs = doc.createElementNS('http://www.w3.org/2000/svg', 'defs');
      svg.insertBefore(defs, svg.firstChild);
    }

    Array.from(svg.querySelectorAll('g[data-name]')).forEach(g => {
      // Only process top-level node container `<g data-name="X">` (not nested child `<g data-name="X">`)
      if (g.parentElement && g.parentElement.closest('g[data-name]')) return;

      const isAbstract = Array.from(g.querySelectorAll('g')).some(
        sub => (sub.getAttribute('font-style') || '').toLowerCase() === 'italic'
      );
      const boxStroke = isAbstract ? abstractStroke : primaryStroke;
      const boxFill = isAbstract ? abstractFill : cardFill;

      // Direct shape subgroup holds outer `<rect>` and compartment divider `<path>`s
      const shapeGroup = g.firstElementChild;
      if (shapeGroup) {
        const rect = shapeGroup.querySelector('rect');
        const dividers = Array.from(shapeGroup.querySelectorAll('path'));

        // Nomnoml cylinders have a fill rectangle, two sides, a rim and a curved base.
        const rim = shapeGroup.querySelector('ellipse');
        if (rect && rim && dividers.length >= 3) {
          rect.setAttribute('stroke', 'none');
          rect.setAttribute('fill', boxFill);
          for (const part of [rim, ...dividers.splice(0, 3)]) {
            part.setAttribute('stroke', boxStroke);
            part.setAttribute('stroke-width', '1.5');
            if (part.getAttribute('fill') !== 'none') part.setAttribute('fill', boxFill);
          }
        } else if (rect) {
          const rx = 8;
          rect.setAttribute('rx', String(rx));
          rect.setAttribute('ry', String(rx));
          rect.setAttribute('fill', boxFill);
          rect.setAttribute('stroke', boxStroke);
          rect.setAttribute('stroke-width', '1.5');

          // If class has compartments, inject a rounded top header tint band behind the class title!
          if (dividers.length > 0) {
            const dAttr = dividers[0].getAttribute('d') || '';
            const ym = dAttr.match(/M\s*[\d.-]+\s+([\d.-]+)/i);
            if (ym) {
              const divY = parseFloat(ym[1]);
              const x = parseFloat(rect.getAttribute('x') || '0');
              const y = parseFloat(rect.getAttribute('y') || '0');
              const w = parseFloat(rect.getAttribute('width') || '0');
              const h = parseFloat(rect.getAttribute('height') || '0');
              if (divY > y && w > 0 && h > 0) {
                clipSeq += 1;
                const clipId = 'maki-uml-clip-' + slotId + '-' + clipSeq;
                const clipPath = doc.createElementNS('http://www.w3.org/2000/svg', 'clipPath');
                clipPath.setAttribute('id', clipId);
                const clipRect = doc.createElementNS('http://www.w3.org/2000/svg', 'rect');
                clipRect.setAttribute('x', String(x));
                clipRect.setAttribute('y', String(y));
                clipRect.setAttribute('width', String(w));
                clipRect.setAttribute('height', String(h));
                clipRect.setAttribute('rx', String(rx));
                clipRect.setAttribute('ry', String(rx));
                clipPath.appendChild(clipRect);
                defs.appendChild(clipPath);

                const headerBand = doc.createElementNS('http://www.w3.org/2000/svg', 'rect');
                headerBand.setAttribute('x', String(x));
                headerBand.setAttribute('y', String(y));
                headerBand.setAttribute('width', String(w));
                headerBand.setAttribute('height', String(divY - y));
                headerBand.setAttribute('fill', isAbstract ? abstractBandFill : headerBandFill);
                headerBand.setAttribute('stroke', 'none');
                headerBand.setAttribute('clip-path', `url(#${clipId})`);
                shapeGroup.insertBefore(headerBand, rect.nextSibling);

                // Re-draw crisp outer border above header tint so stroke isn't half-covered
                const borderOverlay = rect.cloneNode(false);
                borderOverlay.setAttribute('fill', 'none');
                shapeGroup.appendChild(borderOverlay);
              }
            }
          }
        } else {
          // Non-rect UML shapes (database cylinder, actor, usecase ellipse, package)
          shapeGroup.querySelectorAll('ellipse, circle, polygon, path').forEach(sh => {
            const f = (sh.getAttribute('fill') || '').toLowerCase();
            if (f !== 'none') sh.setAttribute('fill', boxFill);
            sh.setAttribute('stroke', boxStroke);
            sh.setAttribute('stroke-width', '1.5');
          });
        }

        // Crisp 1px compartment separator lines
        dividers.forEach(div => {
          div.setAttribute('stroke', dividerStroke);
          div.setAttribute('stroke-width', '1.1');
        });
      }

      // The first compartment contains the title, even when all compartments are centered.
      g.querySelectorAll('text').forEach(t => {
        const isTitle = shapeGroup?.nextElementSibling?.contains(t);
        if (isTitle) {
          t.setAttribute('font-family', DiagramTheme.font);
          t.setAttribute('font-size', '14px');
          t.setAttribute('font-weight', '600');
          t.setAttribute('fill', isAbstract ? abstractTitleColor : titleColor);
        } else {
          t.setAttribute('font-family', DiagramTheme.mono);
          t.setAttribute('font-size', '13px');
          t.setAttribute('font-weight', '500');
          t.setAttribute('fill', memberColor);
        }
      });
    });

    return new XMLSerializer().serializeToString(svg);
  }

  async function renderAllDiagrams(seq, candidateCards) {
    const cards = candidateCards || document.querySelectorAll('.maki-diagram-card');
    const targetEnvKey = lastRenderEnvKey;
    let mCounter = 0;

    for (const card of cards) {
      if (!card.isConnected || lastRenderEnvKey !== targetEnvKey) continue;
      if (card.dataset.renderedEnv === targetEnvKey || card._inFlightEnv === targetEnvKey) continue;
      // Stop starting brand-new cards if a newer render pass superseded this loop; the newer pass will enqueue them
      if (seq !== renderSeq) break;

      const engine = card.dataset.engine;
      const slotId = card.dataset.slot;
      const cacheKey = engine + ':' + slotId;
      const code = decodeURIComponent(card.dataset.code || '');
      const diagramThemeSig = [
        currentConfig.theme || 'typora',
        currentConfig.isDark ? '1' : '0',
        currentConfig.diagramAccent || '',
        currentConfig.diagramCanvas || ''
      ].join('|');
      const contentCacheKey = engine + ':' + diagramThemeSig + ':' + code;
      const stage = document.getElementById('stage-' + slotId) || card.querySelector('.maki-diagram-stage');
      const errBox = document.getElementById('err-' + slotId) || card.querySelector('.maki-syntax-banner');
      const errMsg = document.getElementById('errmsg-' + slotId) || (errBox && errBox.querySelector('span span'));
      const dot = document.getElementById('dot-' + slotId) || card.querySelector('.maki-dot');
      if (!stage || !errBox || !errMsg || !dot) continue;

      if (lastValidSVGCache.has(contentCacheKey) && engine !== 'plantuml' && engine !== 'puml') {
        stage.innerHTML = lastValidSVGCache.get(contentCacheKey);
        stage.classList.remove('stale');
        errBox.classList.remove('visible');
        dot.classList.remove('warn');
        card.dataset.renderedEnv = targetEnvKey;
        lastValidSVGCache.set(cacheKey, stage.innerHTML);
        continue;
      }

      card._inFlightEnv = targetEnvKey;
      let resolveInFlight;
      card._inFlightPromise = new Promise((r) => { resolveInFlight = r; });
      try {
        let svgMarkup = '';
        if (engine === 'mermaid') {
          mCounter += 1;
          const uniqueId = 'maki_m_' + seq + '_' + mCounter;
          const res = await window.mermaid.render(uniqueId, code);
          svgMarkup = res.svg;
        } else if (engine === 'dot' || engine === 'graphviz') {
          if (!vizInstancePromise) vizInstancePromise = window.Viz.instance();
          const viz = await vizInstancePromise;
          const c = DiagramTheme.colors(currentConfig.isDark);
          const svgEl = viz.renderSVGElement(code, {
            graphAttributes: { bgcolor: 'transparent', fontcolor: c.text, fontsize: '13' },
            nodeAttributes: { fillcolor: c.card, color: c.accent, fontcolor: c.text, margin: '0.31,0.13', fontsize: '15' },
            edgeAttributes: { color: c.line, fontcolor: c.text, fontsize: '12' }
          });
          svgMarkup = harmonizeGraphvizSVG(svgEl, currentConfig.isDark);
        } else if (engine === 'nomnoml') {
          svgMarkup = renderUnifiedNomnomlSVG(code, currentConfig.isDark, slotId);
        } else if (engine === 'markmap') {
          svgMarkup = renderOfflineMarkmapSVG(code, currentConfig.isDark);
        } else if (engine === 'plantuml' || engine === 'puml') {
          // Request local CLI or configured PlantUML rendering from Swift host
          const renderingMsg = t('plantumlRendering').replace('%@', String(currentConfig.plantUMLMode || ''));
          stage.innerHTML = `<div style="font-size:12px;color:var(--fg-sub);padding:12px;">${escapeHTML(renderingMsg)}</div>`;
          const p = new Promise(resolve => {
            pendingPlantUMLResolvers.set(slotId, () => {
              if (card._inFlightEnv === targetEnvKey) {
                card._inFlightEnv = '';
                card._inFlightPromise = null;
              }
              if (resolveInFlight) resolveInFlight();
              resolve();
            });
          });
          card._plantUMLPromise = p;
          postBridge({ type: 'renderPlantUML', slotId, code });
          continue;
        }

        if (svgMarkup) {
          // Complete mounting if this card was retained in the DOM under the same render environment
          if (!card.isConnected || lastRenderEnvKey !== targetEnvKey) continue;
          stage.innerHTML = svgMarkup;
          DiagramTheme.finish(stage.querySelector('svg'), engine, currentConfig.isDark);
          stage.classList.remove('stale');
          errBox.classList.remove('visible');
          dot.classList.remove('warn');
          card.dataset.renderedEnv = targetEnvKey;
          lastValidSVGCache.set(cacheKey, stage.innerHTML);
          lastValidSVGCache.set(contentCacheKey, stage.innerHTML);
          if (lastValidSVGCache.size > 160) {
            const oldest = lastValidSVGCache.keys().next().value;
            if (oldest !== undefined) lastValidSVGCache.delete(oldest);
          }
        }
      } catch (err) {
        if (!card.isConnected || lastRenderEnvKey !== targetEnvKey) continue;
        // Non-Destructive Last-Good SVG Retention!
        const rawErrDetail = String(err && err.message ? err.message : err).slice(0, 600);
        errMsg.dataset.rawError = rawErrDetail;
        const cleanErr = rawErrDetail.split('\n')[0].slice(0, 120);
        if (lastValidSVGCache.has(cacheKey)) {
          stage.innerHTML = lastValidSVGCache.get(cacheKey);
          stage.classList.add('stale');
          errMsg.textContent = t('diagramStalePrefix') + cleanErr;
        } else {
          stage.innerHTML = `<div style="font-size:12px;color:var(--fg-sub);padding:14px;">${escapeHTML(t('diagramWaiting'))}</div>`;
          errMsg.textContent = t('diagramSyntaxPrefix') + cleanErr;
        }
        dot.classList.add('warn');
        errBox.classList.add('visible');
        card.dataset.renderedEnv = targetEnvKey;
      } finally {
        if (engine !== 'plantuml' && engine !== 'puml') {
          if (card._inFlightEnv === targetEnvKey) {
            card._inFlightEnv = '';
            card._inFlightPromise = null;
          }
          if (resolveInFlight) resolveInFlight();
        }
      }
    }
  }

  const pendingPlantUMLResolvers = new Map();

  // Callback from Swift host when PlantUML CLI / Intranet finishes
  window.receivePlantUMLResult = function(slotId, svgOrNull, errorOrNull) {
    const card = document.getElementById('card-' + slotId);
    const stage = document.getElementById('stage-' + slotId);
    const errBox = document.getElementById('err-' + slotId);
    const errMsg = document.getElementById('errmsg-' + slotId);
    const dot = document.getElementById('dot-' + slotId);
    if (!stage) {
      const done = pendingPlantUMLResolvers.get(slotId);
      if (done) { pendingPlantUMLResolvers.delete(slotId); done(); }
      return;
    }
    const cacheKey = 'plantuml:' + slotId;
    if (svgOrNull) {
      stage.innerHTML = svgOrNull;
      DiagramTheme.finish(stage.querySelector('svg'), 'plantuml', currentConfig.isDark);
      stage.classList.remove('stale');
      if (errBox) errBox.classList.remove('visible');
      if (dot) dot.classList.remove('warn');
      lastValidSVGCache.set(cacheKey, stage.innerHTML);
    } else {
      if (lastValidSVGCache.has(cacheKey)) {
        stage.innerHTML = lastValidSVGCache.get(cacheKey);
        stage.classList.add('stale');
      } else {
        stage.innerHTML = `<div style="font-size:12px;color:var(--fg-sub);padding:12px;">${escapeHTML(errorOrNull || t('plantumlNotFound'))}</div>`;
      }
      if (errMsg && errorOrNull) errMsg.textContent = errorOrNull;
      if (errBox && errorOrNull) errBox.classList.add('visible');
      if (dot) dot.classList.add('warn');
    }
    if (card) {
      card.dataset.renderedEnv = lastRenderEnvKey;
    }
    const done = pendingPlantUMLResolvers.get(slotId);
    if (done) {
      pendingPlantUMLResolvers.delete(slotId);
      done();
    }
  };

  // Strict DOM sanitizer executed inside an inert <template> DocumentFragment before DOM insertion
  const FORBIDDEN_TAGS = new Set([
    'SCRIPT', 'IFRAME', 'FRAME', 'FRAMESET', 'OBJECT', 'EMBED', 'APPLET',
    'BASE', 'META', 'LINK', 'STYLE', 'FORM', 'NOSCRIPT', 'TEMPLATE', 'FOREIGNOBJECT'
  ]);
  const INTERNAL_ONLY_TAGS = new Set(['BUTTON', 'INPUT', 'TEXTAREA', 'SELECT', 'OPTION']);
  const URL_ATTRS = new Set(['href', 'src', 'xlink:href', 'action', 'formaction', 'poster', 'cite', 'background']);
  const SAFE_RASTER_DATA_RE = /^data:image\/(?:png|jpe?g|gif|webp|bmp|avif|x-icon);base64,[a-z0-9+/=\s]+$/i;

  function isSafePreviewURL(rawValue, tagName, attrName) {
    const cleaned = String(rawValue || '').replace(/[\u0000-\u0020\u007f]+/g, '');
    if (!cleaned) return true;
    const schemeMatch = cleaned.match(/^([a-zA-Z][a-zA-Z0-9+.-]*):/);
    if (!schemeMatch) {
      return true; // relative path or #anchor
    }
    const scheme = schemeMatch[1].toLowerCase();
    if (scheme === 'http' || scheme === 'https') return true;
    if (scheme === 'mailto' && attrName === 'href') return true;
    if (scheme === 'maki') {
      return tagName === 'IMG' && attrName === 'src' && /^maki:\/\/local\/\?/i.test(cleaned);
    }
    if (scheme === 'data') {
      return tagName === 'IMG' && attrName === 'src' && SAFE_RASTER_DATA_RE.test(cleaned);
    }
    return false;
  }

  function sanitizeRenderedHTMLToFragment(rawHTML, internalStamp) {
    const tpl = document.createElement('template');
    tpl.innerHTML = rawHTML;
    const frag = tpl.content;

    function isStampedInternal(el) {
      if (!internalStamp || !el || !el.closest) return false;
      const host = el.closest('[data-maki-internal]');
      return !!(host && host.getAttribute('data-maki-internal') === internalStamp);
    }

    const allElements = Array.from(frag.querySelectorAll('*'));
    for (const el of allElements) {
      if (!el.isConnected && !frag.contains(el)) continue;
      const tag = (el.tagName || '').toUpperCase();
      const trustedInternal = isStampedInternal(el);

      if (FORBIDDEN_TAGS.has(tag) || (!trustedInternal && INTERNAL_ONLY_TAGS.has(tag))) {
        el.remove();
        continue;
      }

      if (!trustedInternal && (
        el.classList.contains('maki-diagram-card') ||
        el.classList.contains('maki-code-card') ||
        el.classList.contains('maki-table-wrap') ||
        el.classList.contains('maki-table-toolbar') ||
        el.classList.contains('maki-block-editor')
      )) {
        el.classList.remove('maki-diagram-card', 'maki-code-card', 'maki-table-wrap', 'maki-table-toolbar', 'maki-block-editor');
      }

      const attrs = Array.from(el.attributes);
      for (const attr of attrs) {
        const nameLower = attr.name.toLowerCase();
        if (nameLower.startsWith('on') || nameLower === 'srcdoc' || nameLower === 'formaction') {
          el.removeAttribute(attr.name);
          continue;
        }
        if (!trustedInternal && (
          nameLower.startsWith('data-maki-') ||
          nameLower === 'data-raw-md' ||
          nameLower === 'data-slot' ||
          nameLower === 'data-code' ||
          nameLower === 'data-engine' ||
          nameLower === 'contenteditable'
        )) {
          el.removeAttribute(attr.name);
          continue;
        }
        if (URL_ATTRS.has(nameLower) || nameLower === 'href' || nameLower === 'src') {
          if (!isSafePreviewURL(attr.value, tag, nameLower)) {
            el.removeAttribute(attr.name);
          }
          continue;
        }
        if (nameLower === 'style' && !trustedInternal) {
          const valLower = String(attr.value || '').toLowerCase();
          if (valLower.includes('url(') || valLower.includes('expression(') ||
              valLower.includes('@import') || valLower.includes('behavior:') ||
              valLower.includes('-moz-binding')) {
            el.removeAttribute(attr.name);
          }
        }
      }
    }

    if (internalStamp) {
      frag.querySelectorAll('[data-maki-internal]').forEach((el) => {
        el.removeAttribute('data-maki-internal');
      });
    }
    return frag;
  }

  // Block-level DOM Diffing Helpers (preserves unchanged diagrams, KaTeX formulas, images, and top-level text nodes)
  function computeBlockSignature(node) {
    if (!node) return '';
    if (node.nodeType === Node.TEXT_NODE) {
      return 'TXT|' + (node.nodeValue || '');
    }
    if (node.nodeType !== Node.ELEMENT_NODE) {
      return 'NODE|' + node.nodeType + '|' + (node.nodeValue || '');
    }
    const el = node;
    if (el.classList.contains('maki-diagram-card')) {
      return 'DIAG|' + (el.dataset.engine || '') + '|' + (el.dataset.code || '');
    }
    if (el.classList.contains('maki-code-card')) {
      const langEl = el.querySelector('.maki-code-lang');
      const btn = el.querySelector('[data-maki-action="copy-code"]');
      return 'CODE|' + (langEl ? langEl.innerHTML : '') + '|' + (btn ? (btn.dataset.raw || '') : el.innerHTML);
    }
    // Normalize out data-line-start / data-line-end so blocks shifted vertically by edits above keep their identity
    const normalizedOuter = el.outerHTML.replace(/\sdata-line-(?:start|end)="[^"]*"/g, '');
    return 'BLK|' + normalizedOuter;
  }

  function updateBlockLineMetadata(existing, incoming) {
    if (!existing || !incoming) return;
    if (existing.nodeType !== Node.ELEMENT_NODE || incoming.nodeType !== Node.ELEMENT_NODE) return;
    const oldStart = existing.dataset.lineStart ? parseInt(existing.dataset.lineStart, 10) : NaN;
    const newStart = incoming.dataset.lineStart ? parseInt(incoming.dataset.lineStart, 10) : NaN;
    const lineDelta = (!Number.isNaN(oldStart) && !Number.isNaN(newStart)) ? (newStart - oldStart) : 0;

    if (incoming.dataset.lineStart) {
      existing.dataset.lineStart = incoming.dataset.lineStart;
    } else {
      delete existing.dataset.lineStart;
    }
    if (incoming.dataset.lineEnd) {
      existing.dataset.lineEnd = incoming.dataset.lineEnd;
    } else {
      delete existing.dataset.lineEnd;
    }

    if (lineDelta !== 0) {
      existing.querySelectorAll('[data-line-start], [data-line-end], [data-maki-action="jump-line"]').forEach((desc) => {
        if (desc.dataset.lineStart) {
          const s = parseInt(desc.dataset.lineStart, 10);
          if (!Number.isNaN(s)) desc.dataset.lineStart = String(s + lineDelta);
        }
        if (desc.dataset.lineEnd) {
          const e = parseInt(desc.dataset.lineEnd, 10);
          if (!Number.isNaN(e)) desc.dataset.lineEnd = String(e + lineDelta);
        }
        if (desc.dataset.makiAction === 'jump-line' && desc.dataset.line) {
          const l = parseInt(desc.dataset.line, 10);
          if (!Number.isNaN(l)) desc.dataset.line = String(l + lineDelta);
        }
      });
    }

    if (incoming.id && existing.id !== incoming.id && /^H[1-6]$/.test(existing.tagName)) {
      existing.id = incoming.id;
    }
    const existingHeadings = existing.querySelectorAll('h1[id], h2[id], h3[id], h4[id], h5[id], h6[id]');
    if (existingHeadings.length > 0) {
      const incomingHeadings = incoming.querySelectorAll('h1[id], h2[id], h3[id], h4[id], h5[id], h6[id]');
      if (existingHeadings.length === incomingHeadings.length) {
        for (let i = 0; i < existingHeadings.length; i++) {
          if (incomingHeadings[i].id && existingHeadings[i].id !== incomingHeadings[i].id) {
            existingHeadings[i].id = incomingHeadings[i].id;
          }
        }
      }
    }
  }

  function runKaTeXOnElement(rootEl) {
    if (currentConfig.enableKaTeX && window.renderMathInElement && rootEl) {
      try {
        window.renderMathInElement(rootEl, {
          delimiters: [
            { left: '$$', right: '$$', display: true },
            { left: '$', right: '$', display: false },
            { left: '\\[', right: '\\]', display: true },
            { left: '\\(', right: '\\)', display: false }
          ],
          throwOnError: false
        });
      } catch (_) {}
    }
  }

  function collectUnfinishedDiagrams(container) {
    return Array.from(container.querySelectorAll('.maki-diagram-card')).filter(
      (card) => card.dataset.renderedEnv !== lastRenderEnvKey && card._inFlightEnv !== lastRenderEnvKey
    );
  }

  function reconcilePreviewBlocks(container, cleanFragment, forceFullReplace) {
    const incoming = Array.from(cleanFragment.childNodes);
    for (const inc of incoming) {
      inc._makiSig = computeBlockSignature(inc);
    }

    const existing = Array.from(container.childNodes);
    if (forceFullReplace || existing.length === 0 || existing.some(n => !n._makiSig)) {
      container.replaceChildren(cleanFragment);
      upgradeCalloutsAndTaskLists(container);
      runKaTeXOnElement(container);
      Array.from(container.childNodes).forEach((n) => {
        if (!n._makiSig) n._makiSig = computeBlockSignature(n);
      });
      return Array.from(container.querySelectorAll('.maki-diagram-card'));
    }

    if (incoming.length === 0) {
      container.replaceChildren();
      return [];
    }

    const oldLen = existing.length;
    const newLen = incoming.length;
    const minLen = Math.min(oldLen, newLen);

    let prefix = 0;
    while (prefix < minLen && existing[prefix]._makiSig === incoming[prefix]._makiSig) {
      updateBlockLineMetadata(existing[prefix], incoming[prefix]);
      prefix += 1;
    }

    let suffix = 0;
    const maxSuffix = minLen - prefix;
    while (suffix < maxSuffix &&
           existing[oldLen - 1 - suffix]._makiSig === incoming[newLen - 1 - suffix]._makiSig) {
      updateBlockLineMetadata(existing[oldLen - 1 - suffix], incoming[newLen - 1 - suffix]);
      suffix += 1;
    }

    if (prefix === oldLen && prefix === newLen) {
      return collectUnfinishedDiagrams(container);
    }

    // Build signature pool & last-good diagram SVG fallback map from old middle slice
    const oldMidStart = prefix;
    const oldMidEnd = oldLen - suffix;
    const reusableBySig = new Map();
    const evictedDiagramSVGByEngine = new Map();

    for (let i = oldMidStart; i < oldMidEnd; i++) {
      const node = existing[i];
      const sig = node._makiSig;
      if (sig) {
        let bucket = reusableBySig.get(sig);
        if (!bucket) {
          bucket = [];
          reusableBySig.set(sig, bucket);
        }
        bucket.push(node);
      }
      if (node.nodeType === Node.ELEMENT_NODE && node.classList.contains('maki-diagram-card')) {
        const eng = node.dataset.engine || '';
        const oldSlot = node.dataset.slot || '';
        const cached = lastValidSVGCache.get(eng + ':' + oldSlot);
        if (cached && !evictedDiagramSVGByEngine.has(eng)) {
          evictedDiagramSVGByEngine.set(eng, cached);
        }
      }
    }

    const newMidEnd = newLen - suffix;
    const desiredMiddle = [];
    const upgradedTables = [];

    for (let j = prefix; j < newMidEnd; j++) {
      const inc = incoming[j];
      const bucket = reusableBySig.get(inc._makiSig);
      if (bucket && bucket.length > 0) {
        const reused = bucket.shift();
        updateBlockLineMetadata(reused, inc);
        desiredMiddle.push(reused);
      } else if (inc.nodeType !== Node.ELEMENT_NODE) {
        const holder = document.createElement('div');
        holder.appendChild(inc);
        runKaTeXOnElement(holder);
        Array.from(holder.childNodes).forEach((child) => {
          child._makiSig = computeBlockSignature(child);
          desiredMiddle.push(child);
        });
      } else {
        // Prepare new element block inside a temporary wrapper so callout / table upgrades can replace it cleanly
        const holder = document.createElement('div');
        holder.appendChild(inc);
        upgradeCalloutsAndTaskLists(holder);
        const upgraded = holder.firstElementChild || inc;
        upgraded._makiSig = inc._makiSig;
        runKaTeXOnElement(upgraded);

        if (upgraded.classList && upgraded.classList.contains('maki-table-wrap')) {
          upgradedTables.push(upgraded);
        }
        if (upgraded.classList && upgraded.classList.contains('maki-diagram-card')) {
          const eng = upgraded.dataset.engine || '';
          const newSlot = upgraded.dataset.slot || '';
          const fallbackSVG = evictedDiagramSVGByEngine.get(eng);
          if (fallbackSVG && !lastValidSVGCache.has(eng + ':' + newSlot)) {
            lastValidSVGCache.set(eng + ':' + newSlot, fallbackSVG);
          }
        }
        desiredMiddle.push(upgraded);
      }
    }

    // Remove unused old middle nodes first
    const evictedTableStates = [];
    const reusedSet = new Set(desiredMiddle);
    for (let i = oldMidStart; i < oldMidEnd; i++) {
      if (!reusedSet.has(existing[i]) && existing[i].parentNode === container) {
        if (existing[i].nodeType === Node.ELEMENT_NODE &&
            existing[i].classList.contains('maki-table-wrap') &&
            existing[i]._makiTableState) {
          evictedTableStates.push(existing[i]._makiTableState);
        }
        container.removeChild(existing[i]);
      }
    }

    // Anchor node right after the middle slice (first suffix node, or null)
    const anchorAfterMiddle = (suffix > 0) ? existing[oldLen - suffix] : null;
    for (const node of desiredMiddle) {
      if (node.parentNode !== container || node.nextSibling !== anchorAfterMiddle) {
        container.insertBefore(node, anchorAfterMiddle);
      }
    }

    if (upgradedTables.length === 1 && evictedTableStates.length === 1 && upgradedTables[0]._makiApplyTableState) {
      upgradedTables[0]._makiApplyTableState(evictedTableStates[0]);
    }

    return collectUnfinishedDiagrams(container);
  }

  // Main entry point invoked by Swift WKWebView
  window.renderMakiDocument = async function(payload) {
    renderSeq += 1;
    const seq = renderSeq;
    Object.assign(currentConfig, {
      forceDark: false,
      customCSS: '',
      diagramAccent: null,
      diagramCanvas: null,
      isAICandidatePreview: false,
      enableBlockInlineEdit: false
    }, payload.config || {});

    const prevSourceMarkdown = currentSourceMarkdown;
    const incomingMarkdown = payload.markdown || '';
    const sameMarkdown = (incomingMarkdown === prevSourceMarkdown);
    const pendingEditorSnapshot = captureActiveBlockEditorState();

    currentSourceMarkdown = incomingMarkdown;
    currentSourceLines = splitSourceLines(currentSourceMarkdown);

    const htmlEl = document.documentElement;
    if (currentConfig.htmlLang) {
      htmlEl.setAttribute('lang', currentConfig.htmlLang);
    }
    applyStaticLocalizedLabels();
    const effectiveDark = (currentConfig.forceDark || currentConfig.theme === 'nord') ? true : !!currentConfig.isDark;
    currentConfig.isDark = effectiveDark;
    const isExportClean = htmlEl.classList.contains('maki-export-clean');
    const blockEditEnabled = !!(currentConfig.enableBlockInlineEdit && !currentConfig.isAICandidatePreview && !isExportClean);

    htmlEl.setAttribute('data-theme', currentConfig.theme || 'typora');
    htmlEl.setAttribute('data-dark', effectiveDark ? 'true' : 'false');
    htmlEl.setAttribute('data-ai-enabled', currentConfig.enableAI ? 'true' : 'false');
    htmlEl.setAttribute('data-ai-candidate', currentConfig.isAICandidatePreview ? 'true' : 'false');
    htmlEl.setAttribute('data-block-edit', blockEditEnabled ? 'true' : 'false');
    const aiBannerLabel = document.getElementById('maki-ai-candidate-label');
    if (aiBannerLabel) {
      aiBannerLabel.textContent = t('aiCandidateBanner');
    }
    htmlEl.style.setProperty('--base-size', (currentConfig.fontSize || 15) + 'px');
    htmlEl.style.setProperty('--line-height', String(currentConfig.lineHeight || 1.68));
    htmlEl.style.setProperty('--max-width', (currentConfig.maxWidth || 780) + 'px');

    const customStyleEl = document.getElementById('maki-custom-theme-style');
    if (customStyleEl) {
      customStyleEl.textContent = currentConfig.customCSS || '';
    }

    if (typeof DiagramTheme !== 'undefined' && DiagramTheme.setOverrides) {
      if (currentConfig.diagramAccent || currentConfig.diagramCanvas) {
        DiagramTheme.setOverrides({
          accent: currentConfig.diagramAccent || null,
          canvas: currentConfig.diagramCanvas || null
        });
      } else {
        DiagramTheme.setOverrides(null);
      }
    }

    document.getElementById('hljs-light').disabled = effectiveDark;
    document.getElementById('hljs-dark').disabled = !effectiveDark;

    if (window.mermaid) DiagramTheme.configureMermaid(effectiveDark);

    const envKey = [
      currentConfig.theme || 'typora',
      effectiveDark ? '1' : '0',
      currentConfig.customCSS || '',
      currentConfig.diagramAccent || '',
      currentConfig.diagramCanvas || '',
      currentConfig.baseDir || '',
      currentConfig.enableKaTeX ? '1' : '0',
      currentConfig.enableMermaid ? '1' : '0',
      currentConfig.enableGraphviz ? '1' : '0',
      currentConfig.enableMarkmap ? '1' : '0',
      currentConfig.enableNomnoml ? '1' : '0',
      currentConfig.plantUMLMode || '',
      currentConfig.plantUMLServer || '',
      currentConfig.enableTableInlineEdit ? '1' : '0',
      currentConfig.isAICandidatePreview ? 'candidate' : 'source',
      currentConfig.htmlLang || '',
      isExportClean ? 'export' : 'live'
    ].join('|');
    const forceFullReplace = (envKey !== lastRenderEnvKey);
    lastRenderEnvKey = envKey;

    const preserveLiveScroll = !isExportClean;
    const savedScrollX = preserveLiveScroll ? window.scrollX : 0;
    const savedScrollY = preserveLiveScroll ? window.scrollY : 0;
    if (preserveLiveScroll) {
      suppressUserScrollReportUntil = Math.max(suppressUserScrollReportUntil, performance.now() + 140);
    }

    if (activeFindMarks.length > 0) {
      clearMakiFindMarks();
    }

    const shouldRestoreDraft = !!(pendingEditorSnapshot && sameMarkdown && blockEditEnabled);
    const shouldFlushDraftOnDisable = !!(pendingEditorSnapshot && sameMarkdown && !blockEditEnabled && !isExportClean);

    teardownActiveBlockEditorForRender({ keepInlineEditState: shouldRestoreDraft });
    if (shouldFlushDraftOnDisable) {
      commitCapturedBlockEditorSnapshot(pendingEditorSnapshot);
    }
    suppressNextInlineOpenUntilRender = false;
    clearHoveredBlock();

    const container = document.getElementById('doc-container');
    activeInternalStamp = mintInternalStamp();
    let renderedHTML = '';
    let cleanFragment = null;
    try {
      renderedHTML = md.render(payload.markdown || '', {});
    } finally {
      const stamp = activeInternalStamp;
      activeInternalStamp = '';
      cleanFragment = sanitizeRenderedHTMLToFragment(renderedHTML, stamp);
    }

    const pendingDiagrams = reconcilePreviewBlocks(container, cleanFragment, forceFullReplace);
    if (shouldRestoreDraft) {
      const restored = restoreCapturedBlockEditorSnapshot(pendingEditorSnapshot);
      if (!restored) {
        commitCapturedBlockEditorSnapshot(pendingEditorSnapshot);
        notifyInlineEditState(false);
      }
    }
    if (preserveLiveScroll && Math.abs(window.scrollY - savedScrollY) > 1) {
      window.scrollTo({ left: savedScrollX, top: savedScrollY, behavior: 'auto' });
    }
    if (pendingDiagrams.length > 0) {
      await renderAllDiagrams(seq, pendingDiagrams);
    }
    const inFlightPromises = Array.from(container.querySelectorAll('.maki-diagram-card'))
      .filter((c) => c._inFlightEnv === envKey && c._inFlightPromise)
      .map((c) => c._inFlightPromise);
    if (inFlightPromises.length > 0) {
      await Promise.all(inFlightPromises);
    }

    if (seq === renderSeq && activeFindPayload && activeFindPayload.active) {
      applyMakiFindHighlights(Object.assign({}, activeFindPayload, { scroll: false }));
    }
  };

  // In-Document Preview Search & Highlighting
  let activeFindPayload = null;
  let activeFindMarks = [];

  function escapeRegExp(str) {
    return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  }

  function clearMakiFindMarks() {
    const container = document.getElementById('doc-container');
    if (!container) {
      activeFindMarks = [];
      return;
    }
    const marks = container.querySelectorAll('mark.maki-find-mark');
    const touchedParents = new Set();
    marks.forEach((mark) => {
      const parent = mark.parentNode;
      if (!parent) return;
      parent.replaceChild(document.createTextNode(mark.textContent || ''), mark);
      touchedParents.add(parent);
    });
    touchedParents.forEach((p) => p.normalize());
    activeFindMarks = [];
  }

  function buildPreviewFindRegex(query, payload) {
    const base = payload.useRegex ? query : escapeRegExp(query);
    const flags = payload.caseSensitive ? 'gu' : 'giu';
    if (payload.wholeWord) {
      try {
        return new RegExp('(?<![\\p{L}\\p{N}_])(?:' + base + ')(?![\\p{L}\\p{N}_])', flags);
      } catch (_) {
        return new RegExp('\\b(?:' + base + ')\\b', payload.caseSensitive ? 'g' : 'gi');
      }
    }
    return new RegExp(base, flags);
  }

  function shouldSkipFindNode(node) {
    let el = node.parentElement;
    while (el && el.id !== 'doc-container') {
      const tag = el.tagName;
      if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT' || tag === 'TEXTAREA' || tag === 'INPUT' || tag === 'BUTTON') {
        return true;
      }
      if (el.classList && (
        el.classList.contains('diagram-toolbar') ||
        el.classList.contains('code-copy-btn') ||
        el.classList.contains('katex-mathml') ||
        el.classList.contains('table-edit-fab')
      )) {
        return true;
      }
      el = el.parentElement;
    }
    return false;
  }

  function setActiveFindMark(index, shouldScroll) {
    if (!activeFindMarks.length) return -1;
    const clamped = Math.max(0, Math.min(index, activeFindMarks.length - 1));
    activeFindMarks.forEach((m, i) => {
      if (i === clamped) {
        m.classList.add('maki-find-current');
      } else {
        m.classList.remove('maki-find-current');
      }
    });
    if (shouldScroll) {
      const target = activeFindMarks[clamped];
      if (target && target.scrollIntoView) {
        target.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }
    }
    return clamped;
  }

  function chooseSyncLineMarkIndex(targetLine, occurrenceOnLine, fallbackIndex) {
    if (!activeFindMarks.length) return -1;
    if (targetLine && targetLine > 0) {
      const inBlockIndices = [];
      let bestIdx = -1;
      let bestDist = Infinity;
      for (let i = 0; i < activeFindMarks.length; i++) {
        const block = activeFindMarks[i].closest('[data-line-start]');
        if (!block) continue;
        const start = parseInt(block.dataset.lineStart || '0', 10);
        const end = parseInt(block.dataset.lineEnd || String(start), 10);
        if (targetLine >= start && targetLine <= Math.max(start, end)) {
          inBlockIndices.push(i);
        }
        const dist = Math.min(Math.abs(targetLine - start), Math.abs(targetLine - end));
        if (dist < bestDist) {
          bestDist = dist;
          bestIdx = i;
        }
      }
      if (inBlockIndices.length > 0) {
        return inBlockIndices[Math.min(occurrenceOnLine || 0, inBlockIndices.length - 1)];
      }
      if (bestIdx >= 0) return bestIdx;
    }
    return Math.max(0, Math.min(fallbackIndex || 0, activeFindMarks.length - 1));
  }

  function applyMakiFindHighlights(payload) {
    clearMakiFindMarks();
    if (!payload || !payload.active || !payload.query) {
      activeFindPayload = null;
      if (payload && payload.reportState) {
        postBridge({ type: 'previewFindState', total: 0, activeIndex: -1, error: null });
      }
      return;
    }

    activeFindPayload = payload;
    const container = document.getElementById('doc-container');
    if (!container) return;

    let regex;
    try {
      regex = buildPreviewFindRegex(payload.query, payload);
    } catch (err) {
      if (payload.reportState) {
        postBridge({
          type: 'previewFindState',
          total: 0,
          activeIndex: -1,
          error: (err && err.message) ? err.message : t('invalidRegex')
        });
      }
      return;
    }

    const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT, null);
    const textNodes = [];
    let current;
    while ((current = walker.nextNode())) {
      if (!current.nodeValue || !current.nodeValue.length) continue;
      if (shouldSkipFindNode(current)) continue;
      textNodes.push(current);
    }

    const marks = [];
    for (const textNode of textNodes) {
      const value = textNode.nodeValue;
      regex.lastIndex = 0;
      const ranges = [];
      let m;
      while ((m = regex.exec(value)) !== null) {
        if (m[0].length === 0) {
          if (regex.lastIndex >= value.length) break;
          const cp = value.codePointAt(regex.lastIndex);
          regex.lastIndex += (cp !== undefined && cp > 0xFFFF) ? 2 : 1;
          continue;
        }
        ranges.push([m.index, m.index + m[0].length]);
      }
      if (!ranges.length) continue;

      const frag = document.createDocumentFragment();
      let cursor = 0;
      for (const [start, end] of ranges) {
        if (start > cursor) {
          frag.appendChild(document.createTextNode(value.slice(cursor, start)));
        }
        const mark = document.createElement('mark');
        mark.className = 'maki-find-mark';
        mark.textContent = value.slice(start, end);
        frag.appendChild(mark);
        marks.push(mark);
        cursor = end;
      }
      if (cursor < value.length) {
        frag.appendChild(document.createTextNode(value.slice(cursor)));
      }
      if (textNode.parentNode) {
        textNode.parentNode.replaceChild(frag, textNode);
      }
    }

    activeFindMarks = marks;
    let chosenIdx = -1;
    if (marks.length > 0) {
      if (payload.mode === 'syncLine') {
        chosenIdx = chooseSyncLineMarkIndex(payload.targetLine, payload.occurrenceOnLine, payload.activeIndex);
      } else {
        chosenIdx = Math.max(0, Math.min(payload.activeIndex || 0, marks.length - 1));
      }
      setActiveFindMark(chosenIdx, !!payload.scroll);
    }

    if (payload.reportState) {
      postBridge({
        type: 'previewFindState',
        total: marks.length,
        activeIndex: chosenIdx,
        error: null
      });
    }
  }

  window.setMakiFindState = function(payload) {
    applyMakiFindHighlights(payload);
  };

  window.focusMakiFindMatch = function(index, shouldScroll) {
    if (!activeFindMarks.length) return;
    setActiveFindMark(index, shouldScroll !== false);
  };

  // Line-Mapped Scroll Synchronization (Bidirectional Editor <-> Preview with block interpolation & loop guard!)
  window.scrollToSourceLine = function(targetLine) {
    suppressUserScrollReportUntil = performance.now() + 160;
    lastReportedPreviewLine = targetLine;
    if (targetLine <= 1.15) {
      window.scrollTo({ top: 0, behavior: 'auto' });
      return;
    }
    const blocks = Array.from(document.querySelectorAll('#doc-container > [data-line-start]'));
    if (blocks.length === 0) return;

    let chosen = blocks[0];
    let nextBlock = null;
    for (let i = 0; i < blocks.length; i++) {
      const s = parseFloat(blocks[i].dataset.lineStart || '1');
      if (s <= targetLine) {
        chosen = blocks[i];
        nextBlock = blocks[i + 1] || null;
      } else {
        nextBlock = blocks[i];
        break;
      }
    }

    const startLine = parseFloat(chosen.dataset.lineStart || '1');
    const endLine = nextBlock
      ? Math.max(startLine + 1, parseFloat(nextBlock.dataset.lineStart || String(startLine + 1)))
      : Math.max(startLine + 1, parseFloat(chosen.dataset.lineEnd || String(startLine + 1)));

    const startTop = chosen.getBoundingClientRect().top + window.scrollY;
    const endTop = nextBlock
      ? (nextBlock.getBoundingClientRect().top + window.scrollY)
      : (startTop + chosen.offsetHeight);

    const ratio = Math.max(0, Math.min(1, (targetLine - startLine) / (endLine - startLine)));
    const targetScrollY = Math.max(0, startTop + (endTop - startTop) * ratio - 22);
    window.scrollTo({ top: targetScrollY, behavior: 'auto' });
  };

  function computeTopVisibleSourceLine() {
    if (window.scrollY <= 4) return 1.0;
    const blocks = document.querySelectorAll('#doc-container > [data-line-start]');
    if (!blocks.length) return 1.0;

    const probeViewportY = 22;
    let chosen = blocks[0];
    let nextBlock = null;

    // Binary search by block bounding-rect top relative to probeViewportY
    let lo = 0;
    let hi = blocks.length - 1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const top = blocks[mid].getBoundingClientRect().top;
      if (top <= probeViewportY) {
        chosen = blocks[mid];
        nextBlock = (mid + 1 < blocks.length) ? blocks[mid + 1] : null;
        lo = mid + 1;
      } else {
        if (mid === 0) {
          nextBlock = blocks[0];
        }
        hi = mid - 1;
      }
    }

    const startLine = parseFloat(chosen.dataset.lineStart || '1');
    const endLine = nextBlock
      ? Math.max(startLine + 1, parseFloat(nextBlock.dataset.lineStart || String(startLine + 1)))
      : Math.max(startLine + 1, parseFloat(chosen.dataset.lineEnd || String(startLine + 1)));

    const chosenRect = chosen.getBoundingClientRect();
    const startTop = chosenRect.top;
    const endTop = nextBlock ? nextBlock.getBoundingClientRect().top : (startTop + Math.max(1, chosenRect.height));
    const spanPx = Math.max(1, endTop - startTop);
    const ratio = Math.max(0, Math.min(1, (probeViewportY - startTop) / spanPx));
    return Math.max(1.0, startLine + (endLine - startLine) * ratio);
  }

  window.addEventListener('scroll', () => {
    if (performance.now() < suppressUserScrollReportUntil) return;
    if (document.documentElement.classList.contains('maki-export-clean')) return;
    const lb = document.getElementById('maki-lightbox');
    if (lb && lb.classList.contains('open')) return;
    if (previewScrollRafPending) return;

    previewScrollRafPending = true;
    requestAnimationFrame(() => {
      previewScrollRafPending = false;
      if (performance.now() < suppressUserScrollReportUntil) return;
      const sourceLine = computeTopVisibleSourceLine();
      if (Math.abs(sourceLine - lastReportedPreviewLine) > 0.08) {
        lastReportedPreviewLine = sourceLine;
        postBridge({ type: 'previewScrolled', line: sourceLine });
      }
    });
  }, { passive: true });

  window.scrollToHeadingAnchor = function(slug) {
    suppressUserScrollReportUntil = performance.now() + 500;
    const el = document.getElementById(slug);
    if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  // Intercept all link clicks and delegated Maki UI actions
  document.addEventListener('click', (e) => {
    const actionBtn = e.target.closest('[data-maki-action]');
    if (actionBtn) {
      if (!e.isTrusted) return;
      e.preventDefault();
      const act = actionBtn.dataset.makiAction;
      if (act === 'lightbox') {
        window.openDiagramLightbox(actionBtn.dataset.slot || '', actionBtn.dataset.label || '');
      } else if (act === 'copy-png') {
        copyDiagramPNG(actionBtn.dataset.slot || '', actionBtn);
      } else if (act === 'copy-svg') {
        copyDiagramSVG(actionBtn.dataset.slot || '', actionBtn);
      } else if (act === 'jump-line') {
        const line = parseInt(actionBtn.dataset.line || '1', 10);
        if (line > 0) jumpToSource(line);
      } else if (act === 'ai-diagram-edit') {
        const card = actionBtn.closest('.maki-diagram-card');
        const line = parseInt((card && card.dataset.lineStart) || '1', 10);
        if (line > 0) postBridge({ type: 'aiEditDiagram', line: line });
      } else if (act === 'ai-diagram-repair') {
        const card = actionBtn.closest('.maki-diagram-card');
        const line = parseInt((card && card.dataset.lineStart) || '1', 10);
        const errSpan = card ? card.querySelector('.maki-syntax-banner [id^="errmsg-"]') : null;
        const rawErr = (errSpan && (errSpan.dataset.rawError || errSpan.textContent)) || '';
        if (line > 0) postBridge({ type: 'aiRepairDiagram', line: line, error: rawErr });
      } else if (act === 'copy-code') {
        copyRawCode(actionBtn);
      } else if (act === 'edit-block') {
        const blockEl = findEditableTopLevelBlock(actionBtn);
        if (blockEl) openInlineBlockEditor(blockEl);
      }
      return;
    }

    const anchor = e.target.closest('a');
    if (!anchor) return;
    const href = anchor.getAttribute('href');
    if (!href) return;
    e.preventDefault();
    if (!e.isTrusted) return;
    postBridge({
      type: 'openLink',
      href: href,
      metaKey: !!(e.metaKey || e.ctrlKey)
    });
  });

  document.addEventListener('dblclick', (e) => {
    if (!e.isTrusted) return;
    const stage = e.target.closest('[data-maki-dblaction="lightbox"]');
    if (stage) {
      window.openDiagramLightbox(stage.dataset.slot || '', stage.dataset.label || '');
      return;
    }
    if (!isBlockInlineEditAllowed()) return;
    if (e.target.closest(
      'button, input, a, textarea, select, [contenteditable="true"], ' +
      '.maki-table-wrap, .maki-diagram-card, .maki-code-header, ' +
      '.maki-block-editor, #maki-lightbox, #maki-block-hover-btn'
    )) {
      return;
    }
    const blockEl = findEditableTopLevelBlock(e.target);
    if (!blockEl) {
      if (e.target === document.body || e.target === document.documentElement || e.target === docContainerEl) {
        openAppendBlockEditor();
      }
      return;
    }
    const sel = window.getSelection && window.getSelection();
    if (sel && sel.removeAllRanges) sel.removeAllRanges();
    openInlineBlockEditor(blockEl);
  });

  // ==============================================================
  // Preview-Mode Inline Block Editor (⌘3 Live Read & Edit)
  // ==============================================================
  let activeBlockEditor = null;
  let hoveredBlockEl = null;
  let inlineEditActiveReported = false;
  let suppressNextInlineOpenUntilRender = false;

  function notifyInlineEditState(active) {
    const next = !!active;
    if (next === inlineEditActiveReported) return;
    inlineEditActiveReported = next;
    postBridge({ type: 'inlineEditState', active: next });
  }

  function splitSourceLines(text) {
    if (!text) return [];
    return String(text).replace(/\r\n/g, '\n').replace(/\r/g, '\n').split('\n');
  }

  function isBlockInlineEditAllowed() {
    return !!(
      currentConfig.enableBlockInlineEdit &&
      !currentConfig.isAICandidatePreview &&
      !document.documentElement.classList.contains('maki-export-clean')
    );
  }

  function extractRawBlockSlice(startLine, endLine) {
    const total = currentSourceLines.length;
    if (total === 0 || !startLine || startLine < 1 || startLine > total) {
      return null;
    }
    const s = Math.max(1, Math.min(startLine, total));
    let e = Math.max(s, Math.min(endLine || s, total));
    while (e > s && currentSourceLines[e - 1].trim() === '') {
      e -= 1;
    }
    return {
      startLine: s,
      endLine: e,
      raw: currentSourceLines.slice(s - 1, e).join('\n')
    };
  }

  function findEditableTopLevelBlock(target) {
    const container = document.getElementById('doc-container');
    if (!container || !target || !target.closest) return null;
    let node = target.nodeType === Node.ELEMENT_NODE ? target : target.parentElement;
    while (node && node.parentElement && node.parentElement !== container) {
      node = node.parentElement;
    }
    if (!node || node.parentElement !== container) return null;
    if (node.classList.contains('maki-table-wrap') || node.classList.contains('maki-block-editor')) {
      return null;
    }
    const startLine = parseInt(node.dataset.lineStart || '0', 10);
    const endLine = parseInt(node.dataset.lineEnd || '0', 10);
    if (!startLine || startLine < 1 || !endLine || endLine < startLine) return null;
    return node;
  }

  function describeBlockLabel(blockEl, startLine, endLine) {
    const rangeTag = startLine === endLine ? ('L' + startLine) : ('L' + startLine + '–' + endLine);
    if (!blockEl) return t('newBlockTag');
    const tag = (blockEl.tagName || '').toUpperCase();
    let kind = 'MARKDOWN';
    if (/^H[1-6]$/.test(tag)) kind = tag;
    else if (blockEl.classList.contains('maki-diagram-card')) kind = (blockEl.dataset.engine || 'DIAGRAM').toUpperCase();
    else if (blockEl.classList.contains('maki-code-card') || tag === 'PRE') kind = 'CODE';
    else if (blockEl.classList.contains('maki-callout')) kind = 'CALLOUT';
    else if (tag === 'BLOCKQUOTE') kind = 'QUOTE';
    else if (tag === 'UL' || tag === 'OL') kind = 'LIST';
    else if (tag === 'HR') kind = 'DIVIDER';
    return `${kind} · ${rangeTag}`;
  }

  function isCodeLikeBlock(blockEl) {
    if (!blockEl) return false;
    const tag = (blockEl.tagName || '').toUpperCase();
    return (
      blockEl.classList.contains('maki-diagram-card') ||
      blockEl.classList.contains('maki-code-card') ||
      tag === 'PRE'
    );
  }

  function autoResizeTextarea(ta) {
    if (!ta) return;
    ta.style.height = 'auto';
    ta.style.height = Math.max(44, ta.scrollHeight) + 'px';
  }

  function replaceTextareaRange(ta, start, end, replacement, selectStart, selectEnd) {
    ta.focus();
    ta.setSelectionRange(start, end);
    let inserted = false;
    try {
      inserted = document.execCommand('insertText', false, replacement);
    } catch (_) {
      inserted = false;
    }
    if (!inserted) {
      ta.setRangeText(replacement, start, end, 'end');
    }
    if (typeof selectStart === 'number' && typeof selectEnd === 'number') {
      ta.setSelectionRange(selectStart, selectEnd);
    }
    autoResizeTextarea(ta);
  }

  function toggleInlineWrapInTextarea(ta, openMarker, closeMarker) {
    const start = ta.selectionStart;
    const end = ta.selectionEnd;
    const val = ta.value;
    const selected = val.slice(start, end);
    const openLen = openMarker.length;
    const closeLen = closeMarker.length;

    if (
      start >= openLen &&
      val.slice(start - openLen, start) === openMarker &&
      val.slice(end, end + closeLen) === closeMarker
    ) {
      replaceTextareaRange(ta, start - openLen, end + closeLen, selected, start - openLen, end - openLen);
      return;
    }
    if (
      selected.length >= openLen + closeLen &&
      selected.startsWith(openMarker) &&
      selected.endsWith(closeMarker)
    ) {
      const unwrapped = selected.slice(openLen, selected.length - closeLen);
      replaceTextareaRange(ta, start, end, unwrapped, start, start + unwrapped.length);
      return;
    }
    const wrapped = openMarker + selected + closeMarker;
    replaceTextareaRange(ta, start, end, wrapped, start + openLen, start + openLen + selected.length);
  }

  window.applyMakiInlineFormat = function(actionName) {
    if (!activeBlockEditor || activeBlockEditor.closed || !activeBlockEditor.textarea) return false;
    const ta = activeBlockEditor.textarea;
    switch (actionName) {
      case 'bold':
        toggleInlineWrapInTextarea(ta, '**', '**');
        return true;
      case 'italic':
        toggleInlineWrapInTextarea(ta, '*', '*');
        return true;
      case 'underline':
        toggleInlineWrapInTextarea(ta, '<u>', '</u>');
        return true;
      case 'code':
        toggleInlineWrapInTextarea(ta, '`', '`');
        return true;
      case 'strikethrough':
        toggleInlineWrapInTextarea(ta, '~~', '~~');
        return true;
      case 'highlight':
        toggleInlineWrapInTextarea(ta, '==', '==');
        return true;
      case 'link': {
        const start = ta.selectionStart;
        const end = ta.selectionEnd;
        const selected = ta.value.slice(start, end);
        const label = selected || 'link';
        const urlPlaceholder = 'https://';
        const replacement = `[${label}](${urlPlaceholder})`;
        const urlStart = start + 1 + label.length + 2;
        replaceTextareaRange(ta, start, end, replacement, urlStart, urlStart + urlPlaceholder.length);
        return true;
      }
      default:
        return false;
    }
  };

  function clearHoveredBlock() {
    if (hoveredBlockEl) {
      hoveredBlockEl.classList.remove('maki-block-hovered');
      hoveredBlockEl = null;
    }
    const btn = document.getElementById('maki-block-hover-btn');
    if (btn) btn.classList.remove('visible');
  }

  function positionHoverEditButton(blockEl) {
    const btn = document.getElementById('maki-block-hover-btn');
    if (!btn || !blockEl || !blockEl.isConnected || activeBlockEditor || !isBlockInlineEditAllowed()) {
      clearHoveredBlock();
      return;
    }
    const rect = blockEl.getBoundingClientRect();
    if (rect.bottom < 8 || rect.top > window.innerHeight - 8 || rect.width < 16) {
      btn.classList.remove('visible');
      return;
    }
    btn.classList.add('visible');
    const btnRect = btn.getBoundingClientRect();
    const top = Math.max(8, Math.min(window.innerHeight - btnRect.height - 8, rect.top + 2));
    const left = Math.max(8, Math.min(window.innerWidth - btnRect.width - 10, rect.right - btnRect.width + 4));
    btn.style.top = Math.round(top) + 'px';
    btn.style.left = Math.round(left) + 'px';
  }

  function setHoveredBlock(blockEl) {
    if (blockEl === hoveredBlockEl) {
      if (blockEl) positionHoverEditButton(blockEl);
      return;
    }
    if (hoveredBlockEl) hoveredBlockEl.classList.remove('maki-block-hovered');
    hoveredBlockEl = blockEl;
    if (hoveredBlockEl) {
      hoveredBlockEl.classList.add('maki-block-hovered');
      positionHoverEditButton(hoveredBlockEl);
    } else {
      const btn = document.getElementById('maki-block-hover-btn');
      if (btn) btn.classList.remove('visible');
    }
  }

  function captureActiveBlockEditorState() {
    if (!activeBlockEditor || activeBlockEditor.closed || !activeBlockEditor.textarea) return null;
    const state = activeBlockEditor;
    return {
      isAppend: !!state.isAppend,
      startLine: state.startLine,
      endLine: state.endLine,
      initialValue: state.initialValue,
      draftValue: state.textarea.value,
      selectionStart: state.textarea.selectionStart,
      selectionEnd: state.textarea.selectionEnd,
      wasFocused: (document.activeElement === state.textarea)
    };
  }

  function buildBlockCommitPayload(snapshot) {
    if (!snapshot) return null;
    const newVal = String(snapshot.draftValue || '');
    if (snapshot.isAppend) {
      if (newVal.trim().length > 0) {
        return { kind: 'appendBlock', markdown: newVal };
      }
      return null;
    }
    const trimmedNewVal = newVal.replace(/\r\n/g, '\n').replace(/\r/g, '\n').replace(/\n+$/, '');
    if (trimmedNewVal !== snapshot.initialValue) {
      return {
        kind: 'updateBlock',
        startLine: snapshot.startLine,
        endLine: snapshot.endLine,
        markdown: newVal
      };
    }
    return null;
  }

  function commitCapturedBlockEditorSnapshot(snapshot) {
    const commit = buildBlockCommitPayload(snapshot);
    if (!commit) return false;
    if (commit.kind === 'appendBlock') {
      postBridge({ type: 'appendBlock', markdown: commit.markdown });
    } else {
      postBridge({
        type: 'updateBlock',
        startLine: commit.startLine,
        endLine: commit.endLine,
        markdown: commit.markdown
      });
    }
    return true;
  }

  function findBlockByLineSpan(startLine, endLine) {
    const container = document.getElementById('doc-container');
    if (!container || !startLine) return null;
    const children = Array.from(container.children);
    for (const el of children) {
      if (el.classList.contains('maki-table-wrap') || el.classList.contains('maki-block-editor')) continue;
      const s = parseInt(el.dataset.lineStart || '0', 10);
      const e = parseInt(el.dataset.lineEnd || '0', 10);
      if (s === startLine && (e === endLine || e >= startLine)) {
        return el;
      }
    }
    return null;
  }

  function restoreCapturedBlockEditorSnapshot(snapshot) {
    if (!snapshot || !isBlockInlineEditAllowed()) return false;
    if (snapshot.isAppend) {
      openAppendBlockEditor({
        draftValue: snapshot.draftValue,
        selectionStart: snapshot.selectionStart,
        selectionEnd: snapshot.selectionEnd,
        focus: snapshot.wasFocused
      });
      return !!activeBlockEditor;
    }
    const blockEl = findBlockByLineSpan(snapshot.startLine, snapshot.endLine);
    if (!blockEl) return false;
    openInlineBlockEditor(blockEl, {
      initialValueOverride: snapshot.initialValue,
      draftValue: snapshot.draftValue,
      selectionStart: snapshot.selectionStart,
      selectionEnd: snapshot.selectionEnd,
      focus: snapshot.wasFocused
    });
    return !!activeBlockEditor;
  }

  function teardownActiveBlockEditorForRender(options) {
    if (!activeBlockEditor) return;
    const keepInlineEditState = !!(options && options.keepInlineEditState);
    const state = activeBlockEditor;
    state.closed = true;
    activeBlockEditor = null;
    if (state.editorEl && state.editorEl.parentNode) {
      state.editorEl.parentNode.removeChild(state.editorEl);
    }
    if (state.blockEl) {
      state.blockEl.style.display = state.originalDisplay || '';
    }
    if (state.isAppend) {
      const zone = document.getElementById('maki-append-zone');
      if (zone) zone.classList.remove('editing');
    }
    if (!keepInlineEditState) {
      notifyInlineEditState(false);
    }
  }

  window.flushMakiInlineEdit = function() {
    if (activeBlockEditor && !activeBlockEditor.closed && activeBlockEditor.textarea) {
      const snapshot = captureActiveBlockEditorState();
      teardownActiveBlockEditorForRender();
      const commit = buildBlockCommitPayload(snapshot);
      if (commit) return commit;
      return { kind: 'none' };
    }

    const activeEl = document.activeElement;
    if (activeEl && activeEl.matches && activeEl.matches('.maki-table-wrap th[contenteditable="true"], .maki-table-wrap td[contenteditable="true"]')) {
      const wrap = activeEl.closest('.maki-table-wrap');
      const tbl = wrap ? wrap.querySelector('table') : null;
      const isDirty = activeEl.dataset.dirty === 'true' ||
        (tbl && Array.from(tbl.querySelectorAll('th, td')).some((c) => c.dataset.dirty === 'true'));
      if (wrap && tbl && isDirty) {
        const sLine = parseInt(wrap.dataset.lineStart || tbl.dataset.lineStart || '0', 10);
        const eLine = parseInt(wrap.dataset.lineEnd || tbl.dataset.lineEnd || '0', 10);
        const mdTable = (sLine && eLine) ? serializeHTMLTableToMarkdown(tbl) : null;
        if (mdTable) {
          tbl.querySelectorAll('th, td').forEach((cell) => {
            if (cell.dataset.dirty === 'true') {
              cell.dataset.rawMd = serializeTableCellToMarkdown(cell);
              cell.dataset.dirty = 'false';
            }
          });
          notifyInlineEditState(false);
          activeEl.blur();
          return {
            kind: 'updateTable',
            startLine: sLine,
            endLine: eLine,
            markdown: mdTable
          };
        }
      }
    }

    return { kind: 'none' };
  };

  function buildBlockEditorCard({ metaText, initialValue, spellcheck, onCommit, onCancel }) {
    const editorEl = document.createElement('div');
    editorEl.className = 'maki-block-editor';

    const bar = document.createElement('div');
    bar.className = 'maki-block-editor-bar';

    const meta = document.createElement('span');
    meta.className = 'maki-block-editor-meta';
    meta.innerHTML = `${MAKI_ICONS.edit}<span>${escapeHTML(metaText)}</span>`;

    const actions = document.createElement('div');
    actions.className = 'maki-block-editor-actions';

    const hint = document.createElement('span');
    hint.className = 'maki-block-editor-hint';
    hint.textContent = '⌘↵ · Esc';

    const cancelBtn = document.createElement('button');
    cancelBtn.type = 'button';
    cancelBtn.className = 'maki-mini-btn';
    cancelBtn.textContent = t('editCancel');
    cancelBtn.addEventListener('mousedown', (e) => { e.preventDefault(); });
    cancelBtn.addEventListener('click', (e) => {
      e.preventDefault();
      onCancel();
    });

    const doneBtn = document.createElement('button');
    doneBtn.type = 'button';
    doneBtn.className = 'maki-mini-btn maki-primary-btn';
    doneBtn.innerHTML = `${MAKI_ICONS.check}<span>${escapeHTML(t('editDone'))}</span>`;
    doneBtn.addEventListener('mousedown', (e) => { e.preventDefault(); });
    doneBtn.addEventListener('click', (e) => {
      e.preventDefault();
      onCommit();
    });

    actions.appendChild(hint);
    actions.appendChild(cancelBtn);
    actions.appendChild(doneBtn);
    bar.appendChild(meta);
    bar.appendChild(actions);

    const ta = document.createElement('textarea');
    ta.className = 'maki-block-textarea';
    ta.value = initialValue;
    ta.rows = Math.max(1, initialValue.split('\n').length);
    ta.spellcheck = !!spellcheck;
    ta.placeholder = t('editTextareaPlaceholder');

    editorEl.appendChild(bar);
    editorEl.appendChild(ta);

    let isComposing = false;
    ta.addEventListener('compositionstart', () => { isComposing = true; });
    ta.addEventListener('compositionend', () => { isComposing = false; });
    ta.addEventListener('input', () => { autoResizeTextarea(ta); });

    ta.addEventListener('keydown', (e) => {
      if (isComposing || e.isComposing || e.keyCode === 229) return;
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        onCancel();
        return;
      }
      if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') {
        e.preventDefault();
        e.stopPropagation();
        onCommit();
        return;
      }
      if (e.key === 'Tab') {
        e.preventDefault();
        const start = ta.selectionStart;
        const end = ta.selectionEnd;
        const val = ta.value;
        if (!e.shiftKey && start === end) {
          replaceTextareaRange(ta, start, end, '  ', start + 2, start + 2);
        } else {
          const lineStart = val.lastIndexOf('\n', start - 1) + 1;
          const blockSlice = val.slice(lineStart, end);
          const lines = blockSlice.split('\n');
          const transformed = lines.map((line) => {
            if (e.shiftKey) {
              if (line.startsWith('  ')) return line.slice(2);
              if (line.startsWith('\t')) return line.slice(1);
              return line;
            }
            return '  ' + line;
          });
          const joined = transformed.join('\n');
          replaceTextareaRange(ta, lineStart, end, joined, lineStart, lineStart + joined.length);
        }
      }
    });

    ta.addEventListener('blur', () => {
      onCommit();
    });

    return { editorEl, textarea: ta };
  }

  function closeActiveBlockEditor(shouldCommit) {
    if (!activeBlockEditor || activeBlockEditor.closed) return;
    const state = activeBlockEditor;
    state.closed = true;
    activeBlockEditor = null;

    const newVal = state.textarea.value;

    if (state.editorEl && state.editorEl.parentNode) {
      state.editorEl.parentNode.removeChild(state.editorEl);
    }
    if (state.blockEl) {
      state.blockEl.style.display = state.originalDisplay || '';
    }
    if (state.isAppend) {
      const zone = document.getElementById('maki-append-zone');
      if (zone) zone.classList.remove('editing');
    }
    notifyInlineEditState(false);

    if (!shouldCommit) return;

    if (state.isAppend) {
      if (newVal.trim().length > 0) {
        suppressNextInlineOpenUntilRender = true;
        setTimeout(() => { suppressNextInlineOpenUntilRender = false; }, 180);
        postBridge({ type: 'appendBlock', markdown: newVal });
      }
      return;
    }

    const trimmedNewVal = newVal.replace(/\r\n/g, '\n').replace(/\r/g, '\n').replace(/\n+$/, '');
    if (trimmedNewVal !== state.initialValue) {
      suppressNextInlineOpenUntilRender = true;
      setTimeout(() => { suppressNextInlineOpenUntilRender = false; }, 180);
      postBridge({
        type: 'updateBlock',
        startLine: state.startLine,
        endLine: state.endLine,
        markdown: newVal
      });
    }
  }

  function openInlineBlockEditor(blockEl, restoreOptions) {
    if (!isBlockInlineEditAllowed() || suppressNextInlineOpenUntilRender || !blockEl || !blockEl.isConnected) return;
    if (activeBlockEditor) {
      const wasSameBlock = (activeBlockEditor.blockEl === blockEl);
      closeActiveBlockEditor(true);
      if (wasSameBlock) return;
    }
    if (!blockEl.isConnected) return;

    const rawStart = parseInt(blockEl.dataset.lineStart || '0', 10);
    const rawEnd = parseInt(blockEl.dataset.lineEnd || '0', 10);
    const slice = extractRawBlockSlice(rawStart, rawEnd);
    if (!slice) return;

    clearHoveredBlock();

    const baseInitial = (restoreOptions && typeof restoreOptions.initialValueOverride === 'string')
      ? restoreOptions.initialValueOverride
      : slice.raw;
    const editorValue = (restoreOptions && typeof restoreOptions.draftValue === 'string')
      ? restoreOptions.draftValue
      : baseInitial;
    const shouldFocus = !restoreOptions || restoreOptions.focus !== false;

    const originalDisplay = blockEl.style.display;
    const { editorEl, textarea } = buildBlockEditorCard({
      metaText: describeBlockLabel(blockEl, slice.startLine, slice.endLine),
      initialValue: editorValue,
      spellcheck: !isCodeLikeBlock(blockEl),
      onCommit: () => closeActiveBlockEditor(true),
      onCancel: () => closeActiveBlockEditor(false)
    });

    activeBlockEditor = {
      closed: false,
      isAppend: false,
      blockEl,
      originalDisplay,
      editorEl,
      textarea,
      startLine: slice.startLine,
      endLine: slice.endLine,
      initialValue: baseInitial
    };

    blockEl.style.display = 'none';
    blockEl.parentNode.insertBefore(editorEl, blockEl.nextSibling);
    autoResizeTextarea(textarea);
    notifyInlineEditState(true);

    if (shouldFocus) {
      textarea.focus({ preventScroll: true });
      const maxPos = textarea.value.length;
      const selStart = (restoreOptions && typeof restoreOptions.selectionStart === 'number')
        ? Math.max(0, Math.min(restoreOptions.selectionStart, maxPos))
        : maxPos;
      const selEnd = (restoreOptions && typeof restoreOptions.selectionEnd === 'number')
        ? Math.max(selStart, Math.min(restoreOptions.selectionEnd, maxPos))
        : selStart;
      textarea.setSelectionRange(selStart, selEnd);
    }
    if (!restoreOptions) {
      editorEl.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    }
  }

  function openAppendBlockEditor(restoreOptions) {
    if (!isBlockInlineEditAllowed()) return;
    if (activeBlockEditor) {
      const wasAppend = activeBlockEditor.isAppend;
      closeActiveBlockEditor(true);
      if (wasAppend) return;
    }

    const zone = document.getElementById('maki-append-zone');
    if (!zone) return;

    clearHoveredBlock();
    zone.classList.add('editing');

    const editorValue = (restoreOptions && typeof restoreOptions.draftValue === 'string')
      ? restoreOptions.draftValue
      : '';
    const shouldFocus = !restoreOptions || restoreOptions.focus !== false;

    const { editorEl, textarea } = buildBlockEditorCard({
      metaText: t('newBlockTag'),
      initialValue: editorValue,
      spellcheck: true,
      onCommit: () => closeActiveBlockEditor(true),
      onCancel: () => closeActiveBlockEditor(false)
    });

    activeBlockEditor = {
      closed: false,
      isAppend: true,
      blockEl: null,
      originalDisplay: '',
      editorEl,
      textarea,
      startLine: 0,
      endLine: 0,
      initialValue: ''
    };

    zone.appendChild(editorEl);
    autoResizeTextarea(textarea);
    notifyInlineEditState(true);
    if (shouldFocus) {
      textarea.focus({ preventScroll: true });
      const maxPos = textarea.value.length;
      const selStart = (restoreOptions && typeof restoreOptions.selectionStart === 'number')
        ? Math.max(0, Math.min(restoreOptions.selectionStart, maxPos))
        : maxPos;
      const selEnd = (restoreOptions && typeof restoreOptions.selectionEnd === 'number')
        ? Math.max(selStart, Math.min(restoreOptions.selectionEnd, maxPos))
        : selStart;
      textarea.setSelectionRange(selStart, selEnd);
    }
    if (!restoreOptions) {
      editorEl.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    }
  }

  // Hover affordance & append-zone event listeners
  const docContainerEl = document.getElementById('doc-container');
  const blockHoverBtn = document.getElementById('maki-block-hover-btn');
  const appendTriggerEl = document.getElementById('maki-append-trigger');

  if (docContainerEl) {
    docContainerEl.addEventListener('mousemove', (e) => {
      if (!isBlockInlineEditAllowed() || activeBlockEditor) {
        if (hoveredBlockEl) clearHoveredBlock();
        return;
      }
      const blockEl = findEditableTopLevelBlock(e.target);
      if (
        !blockEl ||
        blockEl.classList.contains('maki-diagram-card') ||
        blockEl.classList.contains('maki-code-card')
      ) {
        if (hoveredBlockEl) clearHoveredBlock();
        return;
      }
      setHoveredBlock(blockEl);
    }, { passive: true });

    docContainerEl.addEventListener('mouseleave', (e) => {
      if (blockHoverBtn && e.relatedTarget && (e.relatedTarget === blockHoverBtn || blockHoverBtn.contains(e.relatedTarget))) {
        return;
      }
      clearHoveredBlock();
    });
  }

  if (blockHoverBtn) {
    blockHoverBtn.addEventListener('mousedown', (e) => {
      e.preventDefault();
    });
    blockHoverBtn.addEventListener('click', (e) => {
      if (!e.isTrusted || !hoveredBlockEl) return;
      e.preventDefault();
      e.stopPropagation();
      const target = hoveredBlockEl;
      openInlineBlockEditor(target);
    });
    blockHoverBtn.addEventListener('mouseleave', (e) => {
      if (hoveredBlockEl && e.relatedTarget && hoveredBlockEl.contains(e.relatedTarget)) {
        return;
      }
      clearHoveredBlock();
    });
  }

  if (appendTriggerEl) {
    appendTriggerEl.addEventListener('click', (e) => {
      if (!e.isTrusted) return;
      openAppendBlockEditor();
    });
    appendTriggerEl.addEventListener('dblclick', (e) => {
      if (!e.isTrusted) return;
      openAppendBlockEditor();
    });
    appendTriggerEl.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' || e.key === ' ') {
        e.preventDefault();
        openAppendBlockEditor();
      }
    });
  }

  window.addEventListener('scroll', () => {
    if (hoveredBlockEl) clearHoveredBlock();
  }, { passive: true });
  window.addEventListener('resize', () => {
    if (hoveredBlockEl) positionHoverEditButton(hoveredBlockEl);
    if (activeBlockEditor && activeBlockEditor.textarea) {
      autoResizeTextarea(activeBlockEditor.textarea);
    }
  }, { passive: true });

  function jumpToSource(line) {
    postBridge({ type: 'jumpToLine', line: line });
  }

  function flashButtonSuccess(btn, label) {
    if (!btn) return;
    if (!btn.dataset.origHtml) btn.dataset.origHtml = btn.innerHTML;
    btn.innerHTML = `${MAKI_ICONS.check}<span>${label}</span>`;
    clearTimeout(btn._flashTimer);
    btn._flashTimer = setTimeout(() => {
      if (btn.dataset.origHtml) btn.innerHTML = btn.dataset.origHtml;
    }, 1350);
  }

  function copyRawCode(btn) {
    const raw = decodeURIComponent(btn.dataset.raw || '');
    postBridge({ type: 'copyText', text: raw });
    flashButtonSuccess(btn, t('copied'));
  }

  function copyDiagramSVG(slotId, btn) {
    const svg = document.querySelector('#stage-' + slotId + ' svg');
    if (!svg) return;
    postBridge({ type: 'copyText', text: new XMLSerializer().serializeToString(svg) });
    flashButtonSuccess(btn, t('copied'));
  }

  // Rasterize SVG at 2x Retina onto offscreen Canvas and send PNG Data to macOS NSPasteboard!
  function copyDiagramPNG(slotId, btn) {
    const svg = document.querySelector('#stage-' + slotId + ' svg');
    if (!svg) return;
    rasterizeSVGToPNG(svg, (dataUrl) => {
      postBridge({ type: 'copyPNGDataURL', dataURL: dataUrl });
      flashButtonSuccess(btn, t('copied'));
    });
  }

  function rasterizeSVGToPNG(svgEl, callback) {
    const clone = svgEl.cloneNode(true);
    const box = svgEl.viewBox.baseVal;
    const w = Math.ceil(box.width || svgEl.width.baseVal.value || 600);
    const h = Math.ceil(box.height || svgEl.height.baseVal.value || 400);
    clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
    clone.setAttribute('width', String(w));
    clone.setAttribute('height', String(h));

    const xml = new XMLSerializer().serializeToString(clone);
    const svg64 = btoa(unescape(encodeURIComponent(xml)));
    const img = new Image();
    img.onload = function() {
      const scale = 2;
      const pad = 32;
      const canvas = document.createElement('canvas');
      canvas.width = (w + pad * 2) * scale;
      canvas.height = (h + pad * 2) * scale;
      const ctx = canvas.getContext('2d');
      ctx.scale(scale, scale);
      ctx.fillStyle = DiagramTheme.colors(currentConfig.isDark).canvas;
      ctx.fillRect(0, 0, w + pad * 2, h + pad * 2);
      ctx.drawImage(img, pad, pad, w, h);
      callback(canvas.toDataURL('image/png'));
    };
    img.src = 'data:image/svg+xml;base64,' + svg64;
  }

  // Fullscreen Pan & Zoom Lightbox Logic
  let lbZoom = 1.0, lbPanX = 0, lbPanY = 0, lbDragging = false, lbStartX = 0, lbStartY = 0, activeLbSlot = '';

  function applyLbTransform() {
    const box = document.getElementById('lb-transform-box');
    box.style.transform = `translate(${lbPanX}px, ${lbPanY}px) scale(${lbZoom})`;
    document.getElementById('lb-zoom-label').textContent = Math.round(lbZoom * 100) + '%';
  }

  window.openDiagramLightbox = function(slotId, engineName) {
    const svg = document.querySelector('#stage-' + slotId + ' svg');
    if (!svg) return;
    activeLbSlot = slotId;
    document.getElementById('lb-title').innerHTML = `${MAKI_ICONS.expand}<span>${escapeHTML(engineName)}</span>`;
    const box = document.getElementById('lb-transform-box');
    box.innerHTML = '';
    box.appendChild(svg.cloneNode(true));
    const bounds = svg.viewBox.baseVal;
    lbZoom = Math.max(0.05, Math.min(1, (innerWidth - 48) / (bounds.width || 1), (innerHeight - 104) / (bounds.height || 1)));
    lbPanX = 0; lbPanY = 0;
    applyLbTransform();
    document.getElementById('maki-lightbox').classList.add('open');
  };

  window.closeLightbox = function() {
    document.getElementById('maki-lightbox').classList.remove('open');
  };

  window.zoomLightboxBy = function(delta) {
    lbZoom = Math.min(4.0, Math.max(0.05, +(lbZoom + delta).toFixed(2)));
    applyLbTransform();
  };

  window.resetLightboxTransform = function() {
    lbZoom = 1.0; lbPanX = 0; lbPanY = 0;
    applyLbTransform();
  };

  document.getElementById('lb-copy-btn').addEventListener('click', function(e) {
    if (e.isTrusted && activeLbSlot) copyDiagramPNG(activeLbSlot, this);
  });
  const lbCloseBtn = document.getElementById('lb-close-btn');
  if (lbCloseBtn) lbCloseBtn.addEventListener('click', () => window.closeLightbox());
  const lbZoomOutBtn = document.getElementById('lb-zoom-out-btn');
  if (lbZoomOutBtn) lbZoomOutBtn.addEventListener('click', () => window.zoomLightboxBy(-0.2));
  const lbZoomInBtn = document.getElementById('lb-zoom-in-btn');
  if (lbZoomInBtn) lbZoomInBtn.addEventListener('click', () => window.zoomLightboxBy(0.2));
  const lbResetBtn = document.getElementById('lb-reset-btn');
  if (lbResetBtn) lbResetBtn.addEventListener('click', () => window.resetLightboxTransform());

  const lbVp = document.getElementById('lb-viewport');
  lbVp.addEventListener('wheel', (e) => {
    e.preventDefault();
    const factor = e.deltaY < 0 ? 0.12 : -0.12;
    zoomLightboxBy(factor);
  }, { passive: false });

  lbVp.addEventListener('mousedown', (e) => {
    if (e.target.closest('.lb-hud')) return;
    lbDragging = true;
    lbStartX = e.clientX - lbPanX;
    lbStartY = e.clientY - lbPanY;
  });
  window.addEventListener('mousemove', (e) => {
    if (!lbDragging) return;
    lbPanX = e.clientX - lbStartX;
    lbPanY = e.clientY - lbStartY;
    applyLbTransform();
  });
  window.addEventListener('mouseup', () => { lbDragging = false; });
  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') closeLightbox();
  });

  // Export pipeline helper: renders full document in clean export mode, awaits all diagrams/images/fonts, and returns exact dimensions & HTML
  window.prepareMakiExport = async function(payload) {
    teardownActiveBlockEditorForRender();
    suppressNextInlineOpenUntilRender = false;
    clearHoveredBlock();
    activeFindPayload = null;
    clearMakiFindMarks();
    document.documentElement.classList.add('maki-export-clean');
    await window.renderMakiDocument(payload);

    // Wait for any async PlantUML slots requested during renderAllDiagrams (bounded by timeout)
    const plantUMLPromises = Array.from(document.querySelectorAll('.maki-diagram-card'))
      .map(c => c._plantUMLPromise)
      .filter(Boolean);
    if (plantUMLPromises.length > 0) {
      await Promise.race([
        Promise.all(plantUMLPromises),
        new Promise(res => setTimeout(res, 8000))
      ]);
    }

    if (document.fonts && document.fonts.ready) {
      try {
        await Promise.race([
          document.fonts.ready,
          new Promise(res => setTimeout(res, 1500))
        ]);
      } catch (_) {}
    }
    const imgs = Array.from(document.querySelectorAll('#doc-container img'));
    await Promise.all(imgs.map(img => {
      if (img.complete) return Promise.resolve();
      return new Promise(res => {
        img.addEventListener('load', res, { once: true });
        img.addEventListener('error', res, { once: true });
        setTimeout(res, 1500);
      });
    }));

    // Force synchronous layout flush and settle without hanging on offscreen WebKit rAF throttling
    void document.body.offsetHeight;
    await Promise.race([
      new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r))),
      new Promise(r => setTimeout(r, 80))
    ]);

    const docEl = document.documentElement;
    const container = document.getElementById('doc-container');
    const containerRect = container.getBoundingClientRect();
    const height = Math.max(container.scrollHeight, Math.ceil(containerRect.height));
    const width = Math.max(container.scrollWidth, container.offsetWidth, docEl.clientWidth);

    function parseCSSRGBA(raw) {
      if (!raw) return null;
      const m = raw.match(/rgba?\(\s*([0-9.]+)[\s,]+([0-9.]+)[\s,]+([0-9.]+)(?:[\s,/]+([0-9.]+)(%?))?\s*\)/i);
      if (!m) return null;
      let alpha = 1.0;
      if (m[4] !== undefined) {
        alpha = parseFloat(m[4]);
        if (m[5] === '%') alpha /= 100.0;
      }
      return {
        r: parseFloat(m[1]),
        g: parseFloat(m[2]),
        b: parseFloat(m[3]),
        a: Math.max(0, Math.min(1, alpha))
      };
    }
    function compositeOver(fg, bg) {
      const a = fg.a;
      const inv = 1 - a;
      return {
        r: fg.r * a + bg.r * inv,
        g: fg.g * a + bg.g * inv,
        b: fg.b * a + bg.b * inv,
        a: 1
      };
    }
    function rgbaToHex(c) {
      const toHex = (v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0').toUpperCase();
      return '#' + toHex(c.r) + toHex(c.g) + toHex(c.b);
    }
    const baseCanvas = (docEl.getAttribute('data-dark') === 'true')
      ? { r: 24, g: 26, b: 32, a: 1 }
      : { r: 255, g: 255, b: 255, a: 1 };
    const rootColor = parseCSSRGBA(window.getComputedStyle(docEl).backgroundColor);
    const rootComposited = rootColor ? compositeOver(rootColor, baseCanvas) : baseCanvas;
    const bodyColor = parseCSSRGBA(window.getComputedStyle(document.body).backgroundColor);
    const finalBgColor = bodyColor ? compositeOver(bodyColor, rootComposited) : rootComposited;
    const computedBackgroundHex = rgbaToHex(finalBgColor);

    return {
      width: Math.ceil(width),
      height: Math.ceil(height),
      bodyHTML: container.innerHTML,
      themeAttr: docEl.getAttribute('data-theme') || 'typora',
      darkAttr: docEl.getAttribute('data-dark') || 'false',
      computedBackgroundHex,
      inlineStyleText: Array.from(document.querySelectorAll('head style')).map(s => s.textContent).join('\n')
    };
  };

  // Headless pre-flight diagram syntax validator invoked by AIDiagramValidator
  window.validateMakiDiagram = async function(engine, code) {
    const lang = String(engine || '').toLowerCase();
    const src = String(code || '').trim();
    if (!src) return 'Empty diagram source';
    const valId = 'maki_val_' + Date.now() + '_' + Math.floor(Math.random() * 100000);
    try {
      if (lang === 'mermaid') {
        DiagramTheme.configureMermaid(false);
        const res = await window.mermaid.render(valId, src);
        if (!res || !res.svg || !res.svg.includes('<svg')) {
          return 'Mermaid did not produce valid SVG output';
        }
      } else if (lang === 'dot' || lang === 'graphviz') {
        if (!vizInstancePromise) vizInstancePromise = window.Viz.instance();
        const viz = await vizInstancePromise;
        const svgEl = viz.renderSVGElement(src);
        if (!svgEl) return 'Graphviz did not produce valid SVG output';
      } else if (lang === 'nomnoml') {
        const svg = renderUnifiedNomnomlSVG(src, false, valId);
        if (!svg || !svg.includes('<svg')) return 'Nomnoml did not produce valid SVG output';
      } else if (lang === 'markmap') {
        const svg = renderOfflineMarkmapSVG(src, false);
        if (!svg || !svg.includes('<svg')) return 'Markmap did not produce valid SVG output';
      }
      return '';
    } catch (err) {
      return String(err && err.message ? err.message : err).slice(0, 500);
    } finally {
      const stray = document.getElementById('d' + valId) || document.getElementById(valId);
      if (stray && stray.parentNode) stray.parentNode.removeChild(stray);
    }
  };

  postBridge({ type: 'ready' });

