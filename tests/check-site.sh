#!/usr/bin/env bash
# Builds the site (with drafts) and runs assertions. Run from anywhere.
cd "$(dirname "$0")/.."
FAILS=0
flat() { tr '\n' ' ' < "$1"; }
ok()   { echo "PASS $1"; }
bad()  { echo "FAIL $1"; FAILS=$((FAILS+1)); }
has()  { if flat "$1" | grep -qE "$2"; then ok "$3"; else bad "$3"; fi; }
hasnt(){ if flat "$1" | grep -qE "$2"; then bad "$3"; else ok "$3"; fi; }
count_is() { local n; n=$(flat "$1" | grep -oE "$2" | wc -l); if [ "$n" -eq "$3" ]; then ok "$4"; else bad "$4 (got $n, want $3)"; fi; }
# dom <url-path>: DOM of a page served from _site, after JS runs
dom() { google-chrome --headless=new --disable-gpu --virtual-time-budget=5000 --dump-dom "http://localhost:8765$1" 2>/dev/null; }

LOG=$(mktemp); SERVER=
trap 'rm -f "$LOG"; [ -n "$SERVER" ] && kill $SERVER 2>/dev/null' EXIT

script/site.sh build --drafts >"$LOG" 2>&1 || { cat "$LOG"; echo "FAIL build"; exit 1; }
# surface warnings from a successful build (known GitHub Metadata auth notice filtered)
grep -iE 'warn|error' "$LOG" | grep -v 'GitHub Metadata' | sed 's/^/BUILD WARNING: /'

# server starts after the build (Jekyll recreates _site) and must own the port
python3 -m http.server -d _site 8765 >/dev/null 2>&1 & SERVER=$!
sleep 1
kill -0 $SERVER 2>/dev/null || { echo "FAIL http.server did not start (port 8765 busy?)"; SERVER=; exit 1; }
if dom / | grep -q 'class="site-nav"'; then ok "dom smoke (/)"; else bad "dom smoke (/)"; fi

has _site/index.html 'href="/assets/css/main.css"' "main.css linked"
hasnt _site/index.html 'cayman|minima\b|style\.scss' "old themes gone"
has _site/index.html 'fonts.googleapis.com/css2\?family=Instrument\+Serif' "fonts loaded"
has _site/index.html 'class="site-nav"' "nav present"
has _site/index.html '>Reviews<.*>Notes<.*>Tags<.*>About<' "nav order"
has _site/index.html 'Anh Nguyen' "footer name"
hasnt _site/index.html '@gmail' "email not rendered"
has _site/feed.xml '<feed' "feed builds"
if test -f _site/sitemap.xml; then ok "sitemap builds"; else bad "sitemap builds"; fi

# Task 2: home and list pages
has _site/index.html 'Deep learning &amp; remote sensing,' "hero"
has _site/index.html 'read closely\.' "hero italic"
count_is _site/index.html 'class="post-featured"' 1 "one featured"
has _site/index.html 'Diffusion Models' "post listed on home"
has _site/reviews/index.html 'Diffusion Models' "post on /reviews/"
hasnt _site/reviews/index.html 'class="post-featured"' "no featured on list pages"
has _site/notes/index.html 'Fixture minimal note' "drafts note on /notes/"
hasnt _site/reviews/index.html 'Fixture minimal note' "note not on /reviews/"
if test -f _site/reviews/diffusion-models/index.html; then ok "permalink shape"; else bad "permalink shape"; fi

# Task 3: post layout
P=_site/reviews/fixture-review-edge/index.html
has $P 'class="paper"' "paper block"
count_is $P 'class="btn btn-primary"' 1 "arXiv button"
hasnt $P '>Code' "no Code button without paper.code"
has $P 'id="tldr"' "tldr box"
has $P '\\\(\\beta_t\\\)' "kramdown inline math delimiters"
has $P 'katex@0.16.11' "katex loaded"
has $P '<figcaption' "figure include"
has $P 'MIN READ' "reading time"
N=_site/notes/fixture-minimal-note/index.html
hasnt $N 'class="paper"' "note: no paper block"
hasnt $N 'id="tldr"' "note: no tldr"
has $N '>NOTE<' "note label"

# Task 4: toc, scroll-spy, sidenotes
D=$(dom /reviews/fixture-review-edge/)
count_is <(echo "$D") '<aside class="sidenote"' 3 "3 sidenotes"
hasnt <(echo "$D") 'class="footnotes"' "footnote list removed"
count_is <(echo "$D") 'href="#tldr"' 1 "tldr in toc"
count_is <(echo "$D") '<li><a href="#' 3 "toc = tldr + 2 h2"
has <(echo "$D") 'sn-num">1<.*sn-num">2<.*sn-num">3<' "sidenotes in order"
has <(echo "$D") 'class="katex' "katex rendered"
hasnt <(echo "$D") 'href="#fn:' "no dead footnote links"
has <(echo "$D") 'id="sn-' "sidenote ids"
DN=$(dom /notes/fixture-minimal-note/)
has <(echo "$DN") 'toc-empty' "note: empty toc handled"
hasnt <(echo "$D") '</li>\s*<aside class="sidenote"' "no aside as direct list child"
has <(echo "$D") 'class="on"' "toc active at load"
has _site/reviews/fixture-review-edge/index.html 'class="footnotes"' "no-JS fallback keeps footnotes"

# Task 5: tags, about, 404
has _site/tags/index.html 'id="diffusion"' "tag anchor"
has _site/tags/index.html 'id="generative"' "second tag anchor"
has _site/about/index.html 'deep learning and remote sensing' "about scope"
has _site/about/index.html "Ph\.D\. in Computer Vision" "bio"
has _site/about/index.html 'github.com/zachnguyen03' "github link"
has _site/about/index.html 'x.com/anhsterr' "x link"
hasnt _site/about/index.html '@gmail' "no email"
has _site/404.html 'href="/"' "404 links home"

# Task 6: diffusion review
P=_site/reviews/diffusion-models/index.html
has $P 'arxiv.org/abs/2006.11239' "DDPM arXiv"
hasnt $P '2112.10752' "LDM link removed"
hasnt $P '<aside>' "no Notion aside"
count_is $P '<h2 id=' 6 "6 sections"
has $P 'class="callout"' "callout"
D=$(dom /reviews/diffusion-models/); count_is <(echo "$D") '<aside class="sidenote"' 3 "3 sidenotes"

echo; [ "$FAILS" -eq 0 ] && echo "ALL PASS" || { echo "$FAILS FAILED"; exit 1; }
