#!/usr/bin/env bash
# Muestra la referencia fijada por SHA de la última release de una GitHub Action.
# Uso: scripts/pin-action.sh owner/repo
set -euo pipefail

repo="${1:?Uso: $0 owner/repo}"
tag=$(curl -fsSL "https://api.github.com/repos/${repo}/releases/latest" | jq -r .tag_name)

# Tags anotados apuntan a un objeto tag; ^{} lo resuelve al commit real.
sha=$(git ls-remote "https://github.com/${repo}" "refs/tags/${tag}^{}" | cut -f1)
if [ -z "$sha" ]; then
  sha=$(git ls-remote "https://github.com/${repo}" "refs/tags/${tag}" | cut -f1)
fi

echo "${repo}@${sha} # ${tag}"
