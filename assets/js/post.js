(function () {
  function buildToc(body, toc) {
    var hs = body.querySelectorAll('h2[id]');
    if (!hs.length) { toc.closest('.post-grid').classList.add('toc-empty'); return; }
    var items = [];
    if (document.getElementById('tldr')) items.push(['tldr', 'TL;DR']);
    hs.forEach(function (h) { items.push([h.id, h.textContent]); });
    toc.innerHTML = '<div class="toc-label">CONTENTS</div><ol></ol>';
    var ol = toc.querySelector('ol');
    items.forEach(function (it) {
      var li = document.createElement('li'), a = document.createElement('a');
      a.href = '#' + it[0]; a.textContent = it[1];
      li.appendChild(a); ol.appendChild(li);
    });
  }

  function spy(toc) {
    var links = Array.prototype.slice.call(toc.querySelectorAll('a'));
    var targets = links.map(function (a) { return document.getElementById(a.hash.slice(1)); });
    function update() {
      var cur = 0, y = window.innerHeight * 0.3;
      targets.forEach(function (t, i) { if (t && t.getBoundingClientRect().top <= y) cur = i; });
      links.forEach(function (a, i) { a.classList.toggle('on', i === cur); });
    }
    window.addEventListener('scroll', update, { passive: true });
    update();
  }

  function toSidenotes(body) {
    var refs = body.querySelectorAll('sup[role="doc-noteref"] a[href^="#fn:"]');
    if (!refs.length) return;
    refs.forEach(function (ref, i) {
      var li = document.getElementById(ref.getAttribute('href').slice(1));
      if (!li) return;
      var side = document.createElement('aside');
      side.className = 'sidenote';
      side.id = 'sn-' + ref.textContent + '-' + i;
      ref.setAttribute('href', '#' + side.id);
      var num = document.createElement('span');
      num.className = 'sn-num';
      num.textContent = ref.textContent;
      side.appendChild(num);
      var tmp = li.cloneNode(true);
      tmp.querySelectorAll('a.reversefootnote').forEach(function (a) { a.remove(); });
      // unwrap <p> so the number sits inline with the text
      tmp.querySelectorAll('p').forEach(function (p) {
        while (p.firstChild) p.parentNode.insertBefore(p.firstChild, p);
        p.remove();
      });
      while (tmp.firstChild) side.appendChild(tmp.firstChild);
      var at = ref.closest('p, li, blockquote') || ref.parentNode;
      if (at.tagName === 'LI') { at.appendChild(side); return; }
      // keep order when several refs share one block
      while (at.nextElementSibling && at.nextElementSibling.classList.contains('sidenote')) at = at.nextElementSibling;
      at.parentNode.insertBefore(side, at.nextSibling);
    });
    var fn = body.querySelector('.footnotes');
    if (fn) fn.remove();
  }

  var body = document.querySelector('.post-body'), toc = document.getElementById('toc');
  if (!body || !toc) return;
  buildToc(body, toc);
  if (toc.firstChild) spy(toc);
  toSidenotes(body);
})();
