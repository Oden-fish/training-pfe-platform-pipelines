# Tekton の Task と Pipeline のインストールと実行。Tekton 本体は training-pfe-workshop の make tekton で入れる。
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

CLUSTER_NAME ?= pfe
CONTEXT := kind-$(CLUSTER_NAME)
NAMESPACE := ci
KUBECTL := kubectl --context $(CONTEXT)

# 実行する対象。リポジトリの名前から training-pfe- を除いたもの(例: loan-status-service)
REPO ?=
REVISION ?= main
# clone 元。既定は、このリポジトリと同じ Owner
GIT_BASE ?= $(patsubst %/,%,$(dir $(shell git remote get-url origin)))
# イメージの push 先(例: docker.io/<namespace>)。空のときはテストだけを行う
REGISTRY ?=
# true のときは、publish の後に環境リポジトリへ PR を出す(先に make env-repo-secret でトークンを登録する)
PROMOTE ?= false
ENV_REPO_URL ?= $(GIT_BASE)/training-pfe-loan-screening-environments

# make を実行するイメージ。各リポジトリの Dev Container と同じものを使う
JAVA_REPOS := loan-application-service loan-status-service
GO_REPOS := loan-notification-service bespoke-dev-portal-service dora-metrics-service
NODE_REPOS := loan-portal-service
CHART_REPOS := helm-loan-screening-application
BUILDER_IMAGE ?= $(strip \
  $(if $(filter $(REPO),$(JAVA_REPOS)),mcr.microsoft.com/devcontainers/java:25) \
  $(if $(filter $(REPO),$(GO_REPOS)),mcr.microsoft.com/devcontainers/go:1.27) \
  $(if $(filter $(REPO),$(NODE_REPOS)),mcr.microsoft.com/devcontainers/javascript-node:26) \
  $(if $(filter $(REPO),$(CHART_REPOS)),mcr.microsoft.com/devcontainers/base:ubuntu-24.04))
# 環境リポジトリで書き換える対象(サービスは chart の values での名前)。空のリポジトリは、環境を更新しない
COMPONENT := $(strip \
  $(if $(filter $(REPO),loan-application-service),application) \
  $(if $(filter $(REPO),loan-status-service),status) \
  $(if $(filter $(REPO),loan-notification-service),notification) \
  $(if $(filter $(REPO),loan-portal-service),portal) \
  $(if $(filter $(REPO),$(CHART_REPOS)),chart))
TEST_TARGETS ?= $(if $(filter $(REPO),$(CHART_REPOS)),lint,lint test)
# タグ(v*)のサービスは、イメージを作り直さずに、そのコミットのイメージにタグを追加する(GitHub Actions の tag-targets)
PUBLISH_TARGETS ?= $(if $(filter $(REPO),$(CHART_REPOS)),push,$(if $(and $(filter v%,$(REVISION)),$(COMPONENT)),release-image,image))
export REPO REVISION REGISTRY BUILDER_IMAGE TEST_TARGETS PUBLISH_TARGETS COMPONENT

.PHONY: help
help: ## ターゲットの一覧を表示する
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z0-9_-]+:.*##/ { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: install
install: ## Task と Pipeline を名前空間 ci に入れる
	$(KUBECTL) create namespace $(NAMESPACE) --dry-run=client -o yaml | $(KUBECTL) apply -f -
	$(KUBECTL) apply -k tekton

.PHONY: registry-secret
registry-secret: ## レジストリの認証情報をクラスターに登録する(REGISTRY_USERNAME を指定する。トークンは入力を求める)
	@test -n "$(REGISTRY_USERNAME)" || { echo "REGISTRY_USERNAME=<ユーザー名> を指定してください" >&2; exit 1; }
	@KUBECTL='$(KUBECTL) -n $(NAMESPACE)' REGISTRY_USERNAME='$(REGISTRY_USERNAME)' bash tekton/registry-secret.sh

.PHONY: env-repo-secret
env-repo-secret: ## 環境リポジトリに PR を出すトークンをクラスターに登録する(トークンは入力を求める)
	@KUBECTL='$(KUBECTL) -n $(NAMESPACE)' bash tekton/env-repo-secret.sh

.PHONY: run
run: ## Pipeline を実行する(例: make run REPO=loan-status-service REGISTRY=docker.io/<namespace> PROMOTE=true)
	@test -n "$(BUILDER_IMAGE)" || { echo "REPO には次のどれかを指定してください: $(JAVA_REPOS) $(GO_REPOS) $(NODE_REPOS) $(CHART_REPOS)" >&2; exit 1; }
	@REPO_URL='$(GIT_BASE)/training-pfe-$(REPO)' ENV_REPO_URL='$(if $(filter true,$(PROMOTE)),$(ENV_REPO_URL))' \
	  bash tekton/pipelinerun.sh | $(KUBECTL) -n $(NAMESPACE) create -f -
	@echo "ログを見る: tkn pipelinerun logs --last -f -n $(NAMESPACE)"
