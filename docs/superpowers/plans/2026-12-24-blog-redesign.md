# Anhstein Blog Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the broken theme mix with a hand-built editorial Jekyll site (home, list pages, paper-review post layout with TOC + sidenotes + KaTeX, tags, about) and migrate the diffusion post into a full DDPM review.

**Architecture:** Plain Jekyll built by GitHub Pages' classic build (no theme, whitelisted plugins only). Four layouts, two includes, one CSS file, one small deferred JS file for posts. Math via KaTeX auto-render from jsDelivr. Local build/preview through Docker (`ruby:3.3` + `github-pages` gem); checks are a bash script grepping `_site` plus headless Chrome `--dump-dom` for JS behavior.

**Tech Stack:** Jekyll 3.10 via `github-pages` gem 232, kramdown (GFM input, `math_engine: mathjax`), Rouge, KaTeX 0.16.11, vanilla JS, Google Fonts, Docker, headless Chrome (`/usr/bin/google-chrome`).

**Spec:** `docs/superpowers/specs/2026-12-24-blog-redesign-design.md`

## Global Constraints

- Repo: `~/zachnguyen03.github.io`, branch `master`, served from root. No git identity is configured on this machine: before the first commit ask the owner which `user.name`/`user.email` to use and set them repo-locally. **Never push without the owner's explicit OK.**
- Plugins only: `jekyll-feed`, `jekyll-seo-tag`, `jekyll-sitemap`. No `theme`, no `remote_theme`. No Node/npm/bundler in the repo.
- `baseurl: ""`, `url: "https://zachnguyen03.github.io"`, `permalink: /:categories/:title/`, `author: Anh Nguyen`. All internal links via `relative_url`.
- Exclude from build: `docs/`, `tests/`, `script/`, `.superpowers/`, `Gemfile`, `Gemfile.lock`, `vendor/`.
- Tokens (CSS custom properties, exact): `--bg:#fbfbf9; --ink:#121212; --text:#262626; --muted:#6b6b6b; --faint:#8a8a8a; --rule:#e5e5e0; --accent:#2f5d50; --tint:#eef3f0; --tint-ink:#24493f`.
- Fonts (Google Fonts, one `<link>`): Instrument Serif 400 + italic (display), Inter 400/500/600 (UI), Newsreader 400/600 + italic with opsz (body), JetBrains Mono 400 (code).
- Copy, exact: site title `Anhstein`; hero `Deep learning,` / *`read closely.`* (italic in accent); hero sub-line `Reviews of papers, ideas and tools in AI and ML.`; nav `Reviews · Notes · Tags · About`; type labels `PAPER REVIEW` (category `reviews`) and `NOTE` (category `notes`); footer `Anh Nguyen` + GitHub `zachnguyen03` + X `anhsterr` + RSS. Bio: "I'm a Ph.D. in Computer Vision, working on geospatial and remote sensing AI." Email never rendered.
- Post front matter fields: `title, description, category, tags, tldr, paper{title, authors, venue, arxiv, code?}`.
- Math authoring: `$$…$$` only; write `\mid`, never a bare `|`, inside math (kramdown tables).
- Breakpoint: three-column post grid at `min-width: 1200px` (`180px minmax(0,640px) 200px`, gap 48px); below it, single column, TOC hidden, sidenotes inline.

## Review Focus

1. A note (no `paper`, no `tldr`, no footnotes, no `##`) must render with no empty paper block, no empty TL;DR box, no empty TOC column, and `post.js` must not throw. → Task 3/4 fixture `_drafts/fixture-minimal-note.md` + checks.
2. A review whose `paper` has no `code` shows only the arXiv button. → Task 3 check on the fixture review.
3. A footnote referenced inside a list item, or two footnotes in one paragraph, must become sidenotes in order, placed after that `li`/`p`. → Task 4 fixture + check.
4. With JS disabled, footnotes stay as the normal end-of-post list (JS removes `.footnotes` only after converting). → Task 4 check on the raw `_site` HTML.
5. Long titles and many tag pills at 375px width must wrap, not overflow horizontally. → Task 4 manual screenshot step.

---

## File Structure

| Path | Responsibility |
|---|---|
| `_config.yml` | site settings, plugins, permalink, kramdown, excludes |
| `Gemfile` | `github-pages ~> 232` + platform lines |
| `script/site.sh` | `build` / `serve` via Docker |
| `tests/check-site.sh` | build + grep assertions + headless-Chrome DOM assertions |
| `_layouts/default.html` | `<head>` (fonts, CSS, `{% seo %}`, feed), nav, `<main>`, footer |
| `_layouts/home.html` | hero + `post-list` with featured first post |
| `_layouts/page.html` | simple page (about, tags, list pages, 404) |
| `_layouts/post.html` | post header, paper block, TL;DR, grid, KaTeX + `post.js` |
| `_includes/post-list.html` | list rows; param `featured=true` makes the first entry large |
| `_includes/figure.html` | `<figure>` with `src`, `caption`, optional `alt` |
| `assets/css/main.css` | all styles incl. Rouge colors and responsive rules |
| `assets/js/post.js` | TOC, scroll-spy, footnotes → sidenotes |
| `index.html`, `reviews.html`, `notes.html`, `tags.html`, `about.md`, `404.html` | pages |
| `_posts/2024-02-26-diffusion-models.md` | migrated DDPM review |
| `_drafts/fixture-minimal-note.md`, `_drafts/fixture-review-edge.md` | test fixtures, built only with `--drafts` |

Delete: `index.markdown`, `about.markdown`, `styles.css`, `assets/css/style.scss`.

---

### Task 1: Clean slate, build harness, base layout

**Files:**
- Modify: `_config.yml`, `Gemfile`, `.gitignore` (add `.superpowers/`, `vendor/`), `404.html`
- Delete: `Gemfile.lock` (regenerated), `index.markdown`, `about.markdown`, `styles.css`, root `index.html`, `assets/css/style.scss`
- Create: `script/site.sh`, `tests/check-site.sh`, `_layouts/default.html` (replace), `_layouts/page.html`, `assets/css/main.css`, `index.html` (front matter `layout: home` placeholder until Task 2 — use `layout: page` with title for now)

**Interfaces:**
- Produces: `script/site.sh build [--drafts]` → writes `_site/`; `script/site.sh serve` → http://localhost:4000. Docker command shape: `docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e BUNDLE_PATH=/srv/vendor/bundle -v "$PWD":/srv -w /srv -p 4000:4000 ruby:3.3 bash -c "bundle install --quiet && bundle exec jekyll <cmd>"`.
- Produces: `tests/check-site.sh` with helpers `has <file> <grep -E pattern> <msg>`, `hasnt <file> <pattern> <msg>`, `count_is <file> <pattern> <n> <msg>`, `dom <url-path>` (prints headless-Chrome DOM of a page served by `python3 -m http.server -d _site 8765` started/stopped by the script). Exits non-zero on any failure, prints `PASS`/`FAIL` per line. Builds with `--drafts` first.
- Produces: `default.html` markup `header.site-nav > a.site-title + nav.site-links`, `main#content`, `footer.site-footer`; `<link rel="stylesheet" href="{{ '/assets/css/main.css' | relative_url }}">`; `{% seo %}`, `{% feed_meta %}`. Post layout loads its own scripts at the end of its markup (no head hook).

- [ ] **Step 1: Write `tests/check-site.sh` with the first assertions**

```bash
has _site/index.html 'href="/assets/css/main.css"' "main.css linked"
hasnt _site/index.html 'cayman|minima|style\.scss' "old themes gone"
has _site/index.html 'fonts.googleapis.com/css2\?family=Instrument\+Serif' "fonts loaded"
has _site/index.html 'class="site-nav"' "nav present"
has _site/index.html '>Reviews<.*>Notes<.*>Tags<.*>About<' "nav order"   # grep on tr -d '\n' output
has _site/index.html 'Anh Nguyen' "footer name"
hasnt _site/index.html '@gmail' "email not rendered"
has _site/feed.xml '<feed' "feed builds"
test -f _site/sitemap.xml
```

- [ ] **Step 2: Run it, expect FAIL** — `bash tests/check-site.sh` → `FAIL main.css linked` (old layout). First run also proves Docker + `bundle install` work; if `ruby:3.3` fails on `github-pages 232`, use `ruby:3.2`.
- [ ] **Step 3: Implement** config, Gemfile, deletions, `script/site.sh`, `default.html`, `page.html`, `main.css` (tokens, base typography, nav, footer, `.page` column 680px), restyle `404.html` onto `layout: page`.
- [ ] **Step 4: Run `bash tests/check-site.sh`, expect all PASS.**
- [ ] **Step 5: Commit** — `git add -A && git commit -m "chore: drop themes, add base layout, build and check scripts"` (also commits the spec and this plan).

---

### Task 2: Home and list pages

**Files:**
- Create: `_layouts/home.html`, `_includes/post-list.html`, `reviews.html` (`permalink: /reviews/`), `notes.html` (`permalink: /notes/`)
- Modify: `index.html` (`layout: home`), `assets/css/main.css`, `tests/check-site.sh`
- Also: add minimal front matter to `_posts/2024-02-26-diffusion-models.md` (`title`, `description`, `category: reviews`, `tags: [diffusion, generative]`) so a real post exists; body untouched until Task 6.

**Interfaces:**
- Produces: `{% include post-list.html posts=<array> featured=<bool> %}`. Row markup: `li.post-row > a.post-row-title` + `time.post-row-date` (format `%b %d`); featured markup: `article.post-featured` with `.kick` (`PAPER REVIEW`/`NOTE` + `%b %d, %Y`), `h2.post-featured-title`, `p.post-featured-desc`. Label helper logic: `{% if post.categories contains 'reviews' %}PAPER REVIEW{% else %}NOTE{% endif %}` (inline in the include).
- Consumes: Task 1 `default.html`, check helpers.

- [ ] **Step 1: Add checks**

```bash
has _site/index.html 'Deep learning,' "hero"
has _site/index.html 'read closely\.' "hero italic"
count_is _site/index.html 'class="post-featured"' 1 "one featured"
has _site/index.html 'Diffusion Models' "post listed on home"
has _site/reviews/index.html 'Diffusion Models' "post on /reviews/"
hasnt _site/reviews/index.html 'class="post-featured"' "no featured on list pages"
has _site/notes/index.html 'Fixture minimal note' "drafts note on /notes/"
hasnt _site/reviews/index.html 'Fixture minimal note' "note not on /reviews/"
test -f _site/reviews/diffusion-models/index.html   # permalink shape
```

- [ ] **Step 2: Create `_drafts/fixture-minimal-note.md`** (`title: "Fixture minimal note"`, `category: notes`, `description`, one plain paragraph, no tldr/paper/tags/footnotes/`##`). Run checks → FAIL on hero.
- [ ] **Step 3: Implement** home layout, include, list pages, CSS (hero 54px Instrument Serif, strong rule above list, rows with light rules).
- [ ] **Step 4: Run checks → PASS.**
- [ ] **Step 5: Commit** `feat: home, reviews and notes list pages`.

---

### Task 3: Post layout (header, paper block, TL;DR, KaTeX, figure)

**Files:**
- Create: `_layouts/post.html`, `_includes/figure.html`, `_drafts/fixture-review-edge.md`
- Modify: `assets/css/main.css`, `tests/check-site.sh`

**Interfaces:**
- Produces markup (Task 4 and 6 rely on these exact hooks):
  - `article.post > header.post-head` containing `.kick` (label · `%b %d, %Y` · `N MIN READ` where N = `content | number_of_words | divided_by: 200 | at_least: 1`), `h1.post-title`, `p.post-deck`, and (only if `page.paper`) `dl.paper` with rows `PAPER/AUTHORS/VENUE` and `.btns` holding `a.btn.btn-primary` (arXiv), optional `a.btn` (Code), `a.btn.tag` per tag → `/tags/#<slug>`.
  - `div.post-grid > nav#toc.toc` (empty) + `div.post-body` whose first child is `div#tldr.tldr` (only if `page.tldr`; label `TL;DR`) followed by `{{ content }}`.
  - KaTeX CSS + `katex.min.js` + `auto-render.min.js` (0.16.11, jsDelivr, `defer`), auto-render delimiters `\[ \]` display and `\( \)` inline; then `<script defer src="/assets/js/post.js">`.
- Produces: `{% include figure.html src="…" caption="…" alt="…" %}` → `figure.fig > img + figcaption` (CSS counter prints `Fig. n`).
- Consumes: Task 1 `default.html`.

- [ ] **Step 1: Create `_drafts/fixture-review-edge.md`**: `category: reviews`, `tldr`, `paper` without `code`, a very long title, 8 tags, two `##` sections, inline math `$$\beta_t$$`, display math block, a paragraph with two footnotes `[^a][^b]`, a list item with footnote `[^c]`, one figure include.
- [ ] **Step 2: Add checks**

```bash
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
```

- [ ] **Step 3: Run → FAIL. Implement** post layout, figure include, CSS for header/paper/btns/tldr/`.callout` (tint bg, accent left border)/figure/code (Rouge colors from palette), body type 18px/1.72 Newsreader, `h2` 32px Instrument Serif.
- [ ] **Step 4: Run → PASS.**
- [ ] **Step 5: Commit** `feat: post layout with paper block, tldr, katex, figures`.

---

### Task 4: `post.js` — TOC, scroll-spy, sidenotes; responsive grid

**Files:**
- Create: `assets/js/post.js`
- Modify: `assets/css/main.css`, `tests/check-site.sh`

**Interfaces:**
- Consumes: Task 3 hooks `#toc`, `.post-body`, `#tldr`, kramdown footnote markup (`sup[role=doc-noteref] a[href^="#fn:"]`, `div.footnotes li[id^="fn:"]`, `a.reversefootnote`).
- Produces (all in `post.js`, IIFE, no globals):
  - `buildToc(body: Element, toc: Element): void` — if no `h2` in `body`, add class `toc-empty` to `.post-grid` and return. Else list: `TL;DR` → `#tldr` (if present), then each `h2` → `#<id>`. Markup `div.toc-label` "CONTENTS" + `ol > li > a`.
  - `spy(toc: Element): void` — `IntersectionObserver` on targets; active link gets class `on`.
  - `toSidenotes(body: Element): void` — for each footnote ref in document order: clone the `li` content minus `a.reversefootnote`, wrap in `aside.sidenote` with leading `span.sn-num` (same number), insert after `ref.closest('p, li, blockquote')` (fallback: ref's parent). Multiple refs in one block keep order. Then remove `div.footnotes`. No-op if none.
- CSS: `.post-grid` single column by default; `@media (min-width:1200px)` grid `180px minmax(0,640px) 200px`, gap 48px, `.toc` sticky `top:32px`, `.sidenote` `float:right; clear:right; width:200px; margin-right:-248px`; `.toc-empty` grid drops first column. Below 1200px: `.toc{display:none}`, `.sidenote` inline block, 13px Inter, left border `--rule`, tinted. `li > .sidenote` displays as a block under the item.

- [ ] **Step 1: Add DOM checks**

```bash
D=$(dom /reviews/fixture-review-edge/)
count_is <(echo "$D") '<aside class="sidenote"' 3 "3 sidenotes"
hasnt <(echo "$D") 'class="footnotes"' "footnote list removed"
count_is <(echo "$D") 'href="#tldr"' 1 "tldr in toc"
count_is <(echo "$D") '<li><a href="#' 3 "toc = tldr + 2 h2"
has <(echo "$D") 'sn-num">1<.*sn-num">2<.*sn-num">3<' "sidenotes in order"   # on tr -d '\n'
has <(echo "$D") 'class="katex' "katex rendered"
DN=$(dom /notes/fixture-minimal-note/)
has <(echo "$DN") 'toc-empty' "note: empty toc handled"
has _site/reviews/fixture-review-edge/index.html 'class="footnotes"' "no-JS fallback keeps footnotes"
```

(`dom` uses `google-chrome --headless=new --disable-gpu --virtual-time-budget=5000 --dump-dom http://localhost:8765$1`; KaTeX needs network to jsDelivr.)

- [ ] **Step 2: Run → FAIL. Implement** `post.js` and CSS.
- [ ] **Step 3: Run → PASS.**
- [ ] **Step 4: Screenshot check** — `google-chrome --headless=new --window-size=1440,2200 --screenshot=/tmp/…/wide.png http://localhost:8765/reviews/fixture-review-edge/` and same at `375,2200`; Read both images: sidenotes beside refs and TOC visible at 1440; at 375 no horizontal overflow, long title and 8 tag pills wrap, sidenotes inline.
- [ ] **Step 5: Commit** `feat: toc, scroll-spy and sidenotes`.

---

### Task 5: Tags, About, 404

**Files:**
- Create: `tags.html` (`permalink: /tags/`), `about.md` (`permalink: /about/`)
- Modify: `404.html`, `assets/css/main.css`, `tests/check-site.sh`

**Interfaces:**
- Consumes: `page.html`, `post-list.html` (rows only).
- Produces: tags page sections `section#<tag | slugify>` with `h2` tag name + post-list rows; tags sorted alphabetically.

- [ ] **Step 1: Add checks**

```bash
has _site/tags/index.html 'id="diffusion"' "tag anchor"
has _site/tags/index.html 'id="generative"' "second tag anchor"
has _site/about/index.html "Ph\.D\. in Computer Vision" "bio"
has _site/about/index.html 'github.com/zachnguyen03' "github link"
has _site/about/index.html 'x.com/anhsterr' "x link"
hasnt _site/about/index.html '@gmail' "no email"
has _site/404.html 'href="/"' "404 links home"
```

- [ ] **Step 2: Run → FAIL. Implement.** About copy: bio sentence verbatim, then one short paragraph on what the blog is (paper reviews and notes on AI/ML tech), then links. No other claims about the owner.
- [ ] **Step 3: Run → PASS.**
- [ ] **Step 4: Commit** `feat: tags, about and 404 pages`.

---

### Task 6: Migrate the diffusion post into a full DDPM review

**Files:**
- Modify: `_posts/2024-02-26-diffusion-models.md`, `tests/check-site.sh`
- Create (optional): `assets/img/posts/diffusion-models/` for any local figure

**Content contract:**
- Front matter: `title: "Diffusion Models for Generative Modeling"`, `description: "Why denoising step by step works, and the U-Net behind DDPM."`, `category: reviews`, `tags: [diffusion, generative]`, `tldr` (≤ 2 sentences), `paper: {title: "Denoising Diffusion Probabilistic Models", authors: "Ho, Jain, Abbeel", venue: "NeurIPS 2020", arxiv: "https://arxiv.org/abs/2006.11239", code: "https://github.com/hojonathanho/diffusion"}`.
- `##` sections: The core idea · The forward process · The reverse process and training objective · Noise schedules · Architecture · Improvements · My take.
- Must keep every point from the original: step-by-step denoising rationale (the `<aside>` quote becomes a `{: .callout}` blockquote), the three output parameterizations (mean / original image / noise — noise chosen), linear vs cosine schedule problems, U-Net with residual + down/up-sampling and sinusoidal time embedding, Dhariwal & Nichol changes (depth over width, more attention heads, BigGAN residual blocks, AdaGN, classifier guidance mentioned briefly).
- Equations: forward step \(q(x_t\mid x_{t-1})\), closed form \(q(x_t\mid x_0)\) with \(\bar\alpha_t\), simplified loss \(\lVert \epsilon-\epsilon_\theta(x_t,t)\rVert^2\). Values must match the DDPM paper (\(T=1000\), \(\beta_1=10^{-4}\) → \(\beta_T=0.02\) linear).
- Margin notes: cite Improved DDPM (Nichol & Dhariwal 2021, arXiv 2102.09672) for cosine schedule; Diffusion Models Beat GANs (Dhariwal & Nichol 2021, arXiv 2105.05233) for architecture changes; Sohl-Dickstein et al. 2015 (arXiv 1503.03585) for the original quote's source.
- "My take": 2–4 sentences, clearly the owner's perspective; keep it modest and mark it for the owner to rewrite in their own words.
- U-Net figure: keep the existing image via `figure.html` with credit caption, or drop it; do not invent a figure.

- [ ] **Step 1: Add checks**

```bash
P=_site/reviews/diffusion-models/index.html
has $P 'arxiv.org/abs/2006.11239' "DDPM arXiv"
hasnt $P '2112.10752' "LDM link removed"
hasnt $P '<aside>' "no Notion aside"
count_is $P '<h2 id=' 7 "7 sections"
has $P 'class="callout"' "callout"
D=$(dom /reviews/diffusion-models/); count_is <(echo "$D") '<aside class="sidenote"' 3 "3 sidenotes"
```

- [ ] **Step 2: Run → FAIL. Rewrite the post.**
- [ ] **Step 3: Run → PASS; take 1440 and 375 screenshots and Read them.**
- [ ] **Step 4: Commit** `feat: migrate diffusion post to full DDPM review`.
- [ ] **Step 5: Owner gate** — show the owner the rendered post (`script/site.sh serve`, http://localhost:4000/reviews/diffusion-models/) and ask them to check accuracy and rewrite "My take". Apply their edits, re-run checks, commit.

---

### Task 7: Final verification and publish

- [ ] **Step 1:** `bash tests/check-site.sh` → all PASS. Production build without drafts: `script/site.sh build` then `test ! -d _site/notes/fixture-minimal-note && test ! -d _site/reviews/fixture-review-edge` (fixtures not published).
- [ ] **Step 2:** Screenshots of `/`, `/reviews/`, `/tags/`, `/about/`, `/404.html` at 1440 and 375; Read them; fix anything off-spec.
- [ ] **Step 3:** Ask the owner for OK to push. On yes: `git push origin master`. Then wait ~1 min and `curl -s https://zachnguyen03.github.io/ | grep -c 'read closely'` → `1`.
