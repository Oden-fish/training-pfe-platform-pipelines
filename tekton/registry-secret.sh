#!/usr/bin/env bash
# make registry-secret が使う。レジストリの認証情報を、docker の config.json の形で Secret に入れる。
# トークンは標準入力で受け取る(コマンドの引数に書くと、シェルの履歴やプロセスの一覧に残るため)。
set -euo pipefail

# Docker Hub の認証情報のキー。ほかのレジストリでは、ホスト名を指定する(例: registry.example.com)
REGISTRY_SERVER="${REGISTRY_SERVER:-https://index.docker.io/v1/}"

if [[ -t 0 ]]; then
  read -rsp "${REGISTRY_USERNAME} のアクセストークン: " token
  echo >&2
else
  read -r token
fi

auth="$(printf '%s:%s' "$REGISTRY_USERNAME" "$token" | base64 | tr -d '\n')"
printf '{"auths":{"%s":{"auth":"%s"}}}' "$REGISTRY_SERVER" "$auth" \
  | $KUBECTL create secret generic registry-credentials --from-file=config.json=/dev/stdin --dry-run=client -o yaml \
  | $KUBECTL apply --server-side --force-conflicts -f -
