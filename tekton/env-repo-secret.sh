#!/usr/bin/env bash
# make env-repo-secret が使う。環境リポジトリに push し、PR を作るトークンを Secret に入れる。
# トークンは標準入力で受け取る(コマンドの引数に書くと、シェルの履歴やプロセスの一覧に残るため)。
set -euo pipefail

if [[ -t 0 ]]; then
  read -rsp "環境リポジトリのトークン: " token
  echo >&2
else
  read -r token
fi
if [[ -z "$token" ]]; then
  echo "トークンが空です" >&2
  exit 1
fi

printf '%s' "$token" \
  | $KUBECTL create secret generic env-repo-token --from-file=token=/dev/stdin --dry-run=client -o yaml \
  | $KUBECTL apply --server-side --force-conflicts -f -
