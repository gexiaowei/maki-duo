async function renderCandidate(language, code) {
  try {
    let svg;
    if (language === 'mermaid') {
      mermaid.initialize({startOnLoad:false, securityLevel:'strict', suppressErrorRendering:true});
      svg = (await mermaid.render('candidate', code)).svg;
    } else if (language === 'nomnoml') {
      svg = nomnoml.renderSvg(code);
    } else {
      svg = (await Viz.instance()).renderSVGElement(code).outerHTML;
    }
    const root = document.getElementById('result');
    root.innerHTML = svg;
    const el = root.querySelector('svg');
    if (!el || el.querySelector('.error-icon')) return '无法生成有效图表';
    if (!el.hasAttribute('viewBox')) {
      el.setAttribute('viewBox', '0 0 ' + parseFloat(el.getAttribute('width')) + ' ' + parseFloat(el.getAttribute('height')));
    }
    return '';
  } catch (error) { return String(error.message || error).slice(0, 320); }
}
