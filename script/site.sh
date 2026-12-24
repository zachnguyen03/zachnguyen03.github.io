#!/usr/bin/env bash
# usage: script/site.sh build [--drafts] | serve
set -euo pipefail
cd "$(dirname "$0")/.."
cmd="${1:-build}"; shift || true
port=(); [ "$cmd" = serve ] && { set -- --host 0.0.0.0 "$@"; port=(-p 4000:4000); }
exec docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e BUNDLE_PATH=/srv/vendor/bundle \
  -v "$PWD":/srv -w /srv "${port[@]}" ruby:3.3 \
  bash -c "bundle install --quiet && bundle exec jekyll $cmd $*"
