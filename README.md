# training-pfe-platform-pipelines

ゴールデンパスの CI パイプライン (GitHub Actions / Tekton)

プラットフォームチームが用意し、アプリチームが呼び出して使うパイプラインです。処理の中身は各リポジトリの `Makefile` にあり、パイプラインは道具を準備して `make` を呼ぶだけです。そのため、手元、GitHub Actions、Tekton のどれでも同じ処理が動きます。

| 段階 | サービス | Helm chart |
|---|---|---|
| テスト | `make lint test` | `make lint` |
| publish(レジストリに push) | `make image`。タグ `v*` では `make release-image` | `make push` |
| promote(環境リポジトリに PR) | `make print-version` で調べたタグを、環境リポジトリの `make promote` で書き込む | 同じ(chart のバージョン) |

| きっかけ | publish | promote |
|---|---|---|
| PR | しない | しない |
| `main` への push | `sha-<短い SHA>` を push | dev への PR を出し、そのままマージする |
| `release/*` への push | `sha-<短い SHA>` を push | staging への PR を出す |
| タグ `v1.2.3` | サービスは作り直さずに、そのコミットのイメージに `1.2.3` のタグを追加する。chart は `1.2.3` を push | production への PR を出す |

## GitHub Actions

reusable workflow は [`.github/workflows/ci.yaml`](.github/workflows/ci.yaml) です。各リポジトリの `.github/workflows/ci.yaml` から呼びます。

```yaml
name: CI
on:
  pull_request:
  push:
    branches: [main, "release/**"]
    tags: ["v*.*.*"]
permissions:
  contents: read
jobs:
  ci:
    uses: <Owner>/training-pfe-platform-pipelines/.github/workflows/ci.yaml@v1
    with:
      language: java                # java、go、node、none
      tag-targets: release-image    # タグのときに publish で呼ぶターゲット(省略すると publish-targets)
      promote: status               # 環境リポジトリで書き換える対象(省略すると環境を更新しない)
    secrets:
      registry-password: ${{ secrets.REGISTRY_PASSWORD }}
      env-repo-token: ${{ secrets.ENV_REPO_TOKEN }}
```

- PR ではテストだけを行います。`main` と `release/*` への push では、テストの後にイメージを push します。
- push 先は、呼び出し側のリポジトリの変数とシークレットで決まります。`training-pfe-workshop` の `scripts/setup-ci.sh` でまとめて登録します。`IMAGE_NAMESPACE` が未設定のときは、publish のジョブを飛ばします。
- 環境リポジトリ(変数 `ENV_REPO`)とトークン(シークレット `ENV_REPO_TOKEN`)は、`training-pfe-workshop` の `scripts/setup-promote.sh` で登録します。`ENV_REPO` が未設定のときは、promote のジョブを飛ばします。
- `uses:` には式を使えないので、Owner を直接書いています。別の Organization に移植するときは、各リポジトリのこの行を置き換えてください。
- このリポジトリを private にするときは、**Settings → Actions → General → Access** で、Organization 内のほかのリポジトリからの利用を許可してください。

## Tekton

`tekton/` に、GitHub Actions と同じ流れの Pipeline があります。クラスターへの入れ方と動かし方は、`training-pfe-workshop` の Ch3-2 を参照してください。

```bash
make install                                                        # Task と Pipeline を名前空間 ci に入れる
make run REPO=loan-status-service                                   # テストだけ
make registry-secret REGISTRY_USERNAME=<ユーザー名>                 # 認証情報の登録(push するとき)
make run REPO=loan-status-service REGISTRY=docker.io/<namespace>    # テストと push
make env-repo-secret                                                # 環境リポジトリのトークンの登録(promote するとき)
make run REPO=loan-status-service REGISTRY=docker.io/<namespace> PROMOTE=true                      # main → dev
make run REPO=loan-status-service REGISTRY=docker.io/<namespace> PROMOTE=true REVISION=v1.0.0     # タグ → production
```

`REVISION` がタグ(`v*`)のときは、サービスのイメージを作り直さずに、タグを追加します(`make release-image`)。

| ファイル | 内容 |
|---|---|
| `tekton/pipeline-ci.yaml` | Pipeline `ci`(clone → test → publish → promote) |
| `tekton/task-git-clone.yaml` | Git のリポジトリを clone する Task |
| `tekton/task-make.yaml` | `make` を呼ぶ Task。特権の Docker-in-Docker をサイドカーで動かすので、勉強会の KinD の中だけで使う |
| `tekton/task-promote.yaml` | 環境リポジトリを clone して `make promote` を呼ぶ Task |
| `tekton/cache-pvc.yaml` | 依存ライブラリのキャッシュ |

`make` を実行するイメージは、各リポジトリの Dev Container と同じものです(`Makefile` の `BUILDER_IMAGE`)。

## バージョン

利用側は、メジャーバージョンを表す移動タグ `v1` で参照します。変更をリリースするときは、SemVer のタグを付けてから `v1` を動かします。

```bash
git switch main && git pull
git tag v1.0.0
git tag --force v1
git push origin v1.0.0
git push --force origin v1
```
