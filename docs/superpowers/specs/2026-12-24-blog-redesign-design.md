# Anhstein blog redesign — design

Date: 2026-12-24
Repo: `zachnguyen03/zachnguyen03.github.io` (GitHub Pages, branch `master`, root)

## Intent

A personal deep learning study blog: reviews of ML/AI papers plus notes on interesting technologies and articles. Audience is anyone interested in AI/ML; the site doubles as the owner's public profile. The owner wants it **clean, modern, simple, with a touch of elegance**. Claude writes the posts under the owner's direction, so authoring conventions are designed for hand-written Markdown, not imports.

## Goals

- Editorial look ("A3"): large Instrument Serif display headings, Inter UI, Newsreader body, off-white page, one deep green accent, thin black rules.
- Paper reviews read like short academic articles: paper metadata block, TL;DR, sticky contents list, margin notes, equations, captioned figures.
- Deploy stays `git push` to `master`; no build tooling for the owner to maintain.
- Existing diffusion post migrated and rendering as a real post.

## Non-goals (for now)

Comments, dark mode, search, pagination, newsletter, analytics, multiple authors.

## Anti-goals

- Any JS framework, bundler, or Node toolchain in the repo.
- Visual clutter: no cards-with-shadows, no gradients, no more than one accent color.
- Heavy pages: total JS on a post = KaTeX + one small script.

## Constraints

- GitHub Pages classic build: only whitelisted plugins. Use `jekyll-feed`, `jekyll-seo-tag`, `jekyll-sitemap`.
- Kramdown (Pages default) with `math_engine: mathjax`: it emits `\(..\)` / `\[..\]` delimiters; KaTeX auto-render runs client-side on those.
- No Ruby on the owner's machine; Docker is installed. Local preview via a Ruby Docker image with the `github-pages` gem.

## Approaches considered

1. **Plain Jekyll, built by GitHub Pages — chosen.** Drop both themes, own layouts + one CSS file. Math, TOC and sidenotes done client-side. Smallest change, zero deploy setup.
2. Jekyll built by GitHub Actions: any plugin, server-rendered math/TOC. Costs a workflow and switching Pages source. Upgrade path if client-side rendering ever hurts.
3. Rewrite in Astro: components and server-rendered math, but a rewrite plus a JS toolchain — against "simple".

## Design decisions (owner-approved via mockups)

### Visual system

| Token | Value |
|---|---|
| Page background | `#fbfbf9` |
| Ink | `#121212`; body text `#262626`; muted `#6b6b6b`; faint `#737373` (darkened from #8a8a8a for WCAG AA) |
| Rules | strong `1px #121212`, light `1px #e5e5e0` |
| Accent | deep green `#2f5d50`; tint `#eef3f0` (TL;DR, callouts); accent ink on tint `#24493f` |
| Display | Instrument Serif 400 (titles, h2, list titles) |
| UI | Inter 400/500/600 (nav, labels, metadata, captions, buttons) |
| Body | Newsreader 400/600 + italic, ~18px, line-height ~1.7 |
| Code | JetBrains Mono |

Fonts from Google Fonts. Labels are small uppercase Inter with slight letter-spacing (e.g. `PAPER REVIEW · FEB 26, 2024 · 6 MIN READ`). Buttons are pill outlines; the primary (arXiv) is filled green.

### Home page

Top nav: site name `Anhstein` left; `Reviews · Notes · Tags · About` right. Hero: large display tagline "Deep learning & remote sensing, *read closely.*" (italic part in accent green) with one muted line under it. Then posts, newest first: the newest as a featured entry (type label + date row, large title, one-line description), the rest as single rows (title left, short date right) separated by light rules. Strong rule above the list. No pagination.

### Post page (layout "B")

1. Header, centered ~680px column: label row (type · date · reading time), large title, italic deck (`description`).
2. Paper block (reviews only), between strong and light rules: rows `PAPER`, `AUTHORS`, `VENUE`, then buttons `arXiv ↗` (filled), `Code ↗`, and tag pills linking to the Tags page.
3. Three-column body on wide screens: left contents list (sticky, scroll-spy highlights current `##` with a green left bar); center text column (max ~640px) starting with the TL;DR box; right margin notes.
4. Narrow screens: single column, contents list hidden, margin notes shown as small inset blocks right after the paragraph that references them.

Notes (non-review posts) use the same layout without the paper block.

### Other pages

- `/reviews/` and `/notes/`: same list style as home, filtered by category.
- `/tags/`: every tag with its posts, anchors per tag so pills can link to `/tags/#diffusion`.
- `/about/`: owner bio, links (GitHub, X), same page layout as a note without TOC.
- `404`: restyled, minimal.
- Footer on all pages: "Anh Nguyen", GitHub, X (`anhsterr`), RSS.

## Authoring conventions (Claude writes posts this way)

Post file `_posts/YYYY-MM-DD-slug.md`:

```yaml
---
title: "Diffusion Models for Generative Modeling"
description: "Why denoising step by step works, and the U-Net behind DDPM."
category: reviews            # reviews | notes  -> URL /reviews/slug/ or /notes/slug/
tags: [diffusion, generative]
tldr: "Destroy structure with noise step by step, then learn to undo one small step at a time."
paper:                        # reviews only
  title: "Denoising Diffusion Probabilistic Models"
  authors: "Ho, Jain, Abbeel"
  venue: "NeurIPS 2020"
  arxiv: "https://arxiv.org/abs/2006.11239"
  code: "https://github.com/..."   # optional
---
```

- `##` headings = sections; they build the contents list. `###` allowed, not listed.
- Margin notes = kramdown footnotes `[^1]`; JS turns each into a sidenote next to its reference.
- Math: `$$ ... $$` (kramdown handles inline vs display by context).
- Callout: a blockquote followed by `{: .callout}`.
- Figure: `{% include figure.html src="..." caption="..." %}` (numbered "Fig. n" by CSS counter).
- Reading time: word count / 200, computed in Liquid.

## Implementation shape

- `_config.yml`: remove `theme` and `remote_theme`; plugins `jekyll-feed`, `jekyll-seo-tag`, `jekyll-sitemap`; `permalink: /:categories/:title/`; kramdown `math_engine: mathjax`; exclude `docs/`, `.superpowers/`.
- `Gemfile`: just `github-pages` (+ the platform lines). Drop `minima`.
- `_layouts/`: `default.html` (head, nav, footer), `home.html`, `post.html`, `page.html`.
- `_includes/`: `post-list.html` (shared by home/reviews/notes), `figure.html`.
- `assets/css/main.css`: one plain CSS file, tokens as custom properties, Rouge highlight colors included.
- `assets/js/post.js`: build TOC from `h2`, scroll-spy, footnotes → sidenotes. Loaded only on posts, `defer`.
- KaTeX 0.16.x CSS/JS + auto-render from jsDelivr, posts only.
- Delete: root `index.html`, `styles.css`, `assets/css/style.scss`, `index.markdown` (replaced by `index.html` with `layout: home`).
- Add `.superpowers/` to `.gitignore`.
- Migrate `2024-02-26-diffusion-models.md`: add front matter, rewrite Notion-isms (`<aside>`, deep nesting) into the conventions above, keep the owner's content and voice.

## Owner decisions (answered after builder check)

- **Diffusion post: expand.** Rewrite into a full review with `##` sections (e.g. TL;DR, forward process, reverse process & training objective, noise schedules, architecture, improvements), key equations, margin notes. Keep the owner's existing points. Owner reviews it for accuracy before it is pushed. This post is also the test bed for KaTeX, TOC and sidenotes; no separate test post.
- **Reviewed paper: DDPM.** Paper block = *Denoising Diffusion Probabilistic Models*, Ho, Jain, Abbeel, NeurIPS 2020, arXiv 2006.11239, code `https://github.com/hojonathanho/diffusion`. Improved DDPM (Nichol & Dhariwal 2021) and *Diffusion Models Beat GANs* (Dhariwal & Nichol 2021) become margin-note references. Drop the old "Original paper link" (it pointed at Latent Diffusion).
- **Owner name: Anh Nguyen** (footer, About, `author` in config for SEO).
- **Bio:** "I'm a Ph.D. in Computer Vision, working on geospatial and remote sensing AI." About page = that bio, what the blog is for, links to GitHub (`zachnguyen03`) and X (`anhsterr`). No CV / Scholar / LinkedIn links until the owner provides them. Do not publish the email address.

## Builder calls (Claude's, owner may override)

- `baseurl: ""` (currently `"/"`, which breaks relative URLs).
- `/reviews/` and `/notes/` list as plain rows, no featured entry; only home features the newest post.
- Type labels: `PAPER REVIEW` for `reviews`, `NOTE` for `notes`.
- TL;DR is the first item in the contents list (anchor on the TL;DR box).
- New figures stored locally under `assets/img/posts/<slug>/`; the existing hot-linked U-Net image may be replaced by a local copy or a redrawn figure with credit.
- Narrow screens: contents list hidden (sections are short; less UI).

## Left to the builder

- Exact spacing, breakpoints (suggested: three columns ≥ 1200px), hover states.
- Docker image and command for local preview.
- Rouge color choices, within the palette.

## Verification

- Local `jekyll build` passes with no warnings about missing layouts.
- Home, reviews, notes, tags, about, 404 and the diffusion post render; KaTeX renders; TOC highlights while scrolling; sidenotes sit beside their references on wide screens and inline on narrow (check ~375px and ~1440px).
- RSS feed at `/feed.xml` lists the post.
