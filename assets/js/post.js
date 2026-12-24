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
    var links = toc.querySelectorAll('a');
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (!e.isIntersecting) return;
        links.forEach(function (a) { a.classList.toggle('on', a.hash === '#' + e.target.id); });
      });
    }, { rootMargin: '0px 0px -70% 0px' });
    links.forEach(function (a) {
      var t = document.getElementById(a.hash.slice(1));
      if (t) io.observe(t);
    });
  }

  function toSidenotes(body) {
    var refs = body.querySelectorAll('sup[role="doc-noteref"] a[href^="#fn:"]');
    if (!refs.length) return;
    refs.forEach(function (ref) {
      var li = document.getElementById(ref.getAttribute('href').slice(1));
      if (!li) return;
      var side = document.createElement('aside');
      side.className = 'sidenote';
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
