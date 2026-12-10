#!/usr/bin/env bash
# make run が使う。環境変数の値を入れた PipelineRun を標準出力に書く。
set -euo pipefail

cat <<YAML
apiVersion: tekton.dev/v1
kind: PipelineRun
metadata:
  generateName: ${REPO}-
  labels:
    app.kubernetes.io/name: ${REPO}
spec:
  pipelineRef:
    name: ci
  params:
    - { name: repo-url, value: "${REPO_URL}" }
    - { name: revision, value: "${REVISION}" }
    - { name: builder-image, value: "${BUILDER_IMAGE}" }
    - { name: test-targets, value: "${TEST_TARGETS}" }
    - { name: publish-targets, value: "${PUBLISH_TARGETS}" }
    - { name: registry, value: "${REGISTRY}" }
    - { name: env-repo-url, value: "${ENV_REPO_URL}" }
    - { name: promote, value: "${COMPONENT}" }
  workspaces:
    # ソースを置く PVC。PipelineRun ごとに作られ、PipelineRun を消すと一緒に消える
    - name: source
      volumeClaimTemplate:
        spec:
          accessModes: [ReadWriteOnce]
          resources:
            requests:
              storage: 2Gi
YAML

# 認証情報が要るのは push するときだけ
if [[ -n "${REGISTRY}" ]]; then
  cat <<YAML
    - name: dockerconfig
      secret:
        secretName: registry-credentials
YAML
fi
