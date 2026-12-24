# Final fix report
Check: `bash tests/check-site.sh` -> ALL PASS, no BUILD WARNING lines (new: "no dead footnote links", "sidenote ids", "about scope"; hero check now `Deep learning &amp; remote sensing,`).
1. Hero: _layouts/home.html; _config.yml description; about.md paragraph; spec "Home page" + plan Global Constraints copy + plan hero check updated.
2. --faint #737373 and Rouge comment var(--muted): assets/css/main.css; spec token table note added; plan token line updated.
3. Sidenote ids `sn-<num>-<index>`; ref href repointed: assets/js/post.js; DOM checks in tests/check-site.sh.
4. SRI (sha384, `curl -sL url | openssl dgst -sha384 -binary | openssl base64 -A`, katex 0.16.11) in _layouts/post.html:
 - katex.min.css nB0miv6/jRmo5UMMR1wu3Gz6NLsoTkbqJghGIsx//Rlm+ZU03BU6SQNC66uf4l5+
 - katex.min.js 7zkQWkzuo3B5mTepMUcHkMB5jZaolc2xDwL6VFqjFALcbeS9Ggm/Yr2r3Dy4lfFg
 - auto-render.min.js 43gviWU0YVjaDtb/GhzOouOXtZMP/7XUzwPTstBeZFe/+rCMvRwr4yROQP43s0Xk
 "katex rendered" DOM check passes.
5. Row dates `%b %d, %Y`: _includes/post-list.html; no CSS change needed (flex, nowrap date; 375 screenshot fine, long titles wrap).
6. Skip link: _layouts/default.html + CSS appended to main.css.
7. aria-label Primary (default.html) / Contents (post.html).
8. KaTeX init guarded, `defer` removed from inline script (post.html).
9. escape on page.title/description/tldr, post.title/description (post.html, post-list.html).
10. kramdown math_engine: mathjax (_config.yml).
11. arXiv button wrapped in `{% if page.paper.arxiv %}` (post.html).
Screenshots (scratchpad fix-home-1440/375.png, fix-review-1440.png): hero copy correct with green italic line, sub-line updated; dates/labels darker yet quiet, years visible, no bad wrapping at 375; review shows TOC, KaTeX page, and margin sidenote.
