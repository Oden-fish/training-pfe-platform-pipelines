# training-pfe-platform-pipelines

ゴールデンパスの CI パイプライン (GitHub Actions / Tekton)

プラットフォームチームが用意し、アプリチームが呼び出して使うパイプラインです。処理の中身は各リポジトリの `Makefile` にあり、パイプラインは道具を準備して `make` を呼ぶだけです。そのため、手元、GitHub Actions、Tekton のどれでも同じ処理が動きます。

| 段階 | サービス | Helm chart |
|---|---|---|
| テスト | `make lint test` | `make lint` |
| publish(レジストリに push) | `make image` | `make push` |

## GitHub Actions

reusable workflow は [`.github/workflows/ci.yaml`](.github/workflows/ci.yaml) です。各リポジトリの `.github/workflows/ci.yaml` から呼びます。

```yaml
name: CI
on:
  pull_request:
  push:
    branches: [main, "release/**"]
permissions:
  contents: read
jobs:
  ci:
    uses: <Owner>/training-pfe-platform-pipelines/.github/workflows/ci.yaml@v1
    with:
      language: java   # java、go、node、none
    secrets:
      registry-password: ${{ secrets.REGISTRY_PASSWORD }}
```

- PR ではテストだけを行います。`main` と `release/*` への push では、テストの後にイメージを push します。
- push 先は、呼び出し側のリポジトリの変数とシークレットで決まります。`training-pfe-workshop` の `scripts/setup-ci.sh` でまとめて登録します。`IMAGE_NAMESPACE` が未設定のときは、publish のジョブを飛ばします。
- `uses:` には式を使えないので、Owner を直接書いています。別の Organization に移植するときは、各リポジトリのこの行を置き換えてください。
- このリポジトリを private にするときは、**Settings → Actions → General → Access** で、Organization 内のほかのリポジトリからの利用を許可してください。

## バージョン

利用側は、メジャーバージョンを表す移動タグ `v1` で参照します。変更をリリースするときは、SemVer のタグを付けてから `v1` を動かします。

```bash
git switch main && git pull
git tag v1.0.0
git tag --force v1
git push origin v1.0.0
git push --force origin v1
```
