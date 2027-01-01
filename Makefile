# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>

SHELL := bash
SCRIPTS := $(wildcard scripts/*.sh tests/*.sh tests/fixtures/*.sh) $(shell find stage -name '*.sh' | sort)
# The files whose formatting is checked besides the scripts.
TEXTS := pi-gen.pin release.conf examples/image.conf $(shell find stage -type f ! -name '*.sh' | sort)
SHELLCHECK ?= shellcheck

.PHONY: all help fetch tree image clean test format-check lint

all: ## Check the syntax of every script (default target).
	@for script in $(SCRIPTS); do bash -n "$$script" || exit 1; done
	@echo "syntax ok: $(words $(SCRIPTS)) scripts"

fetch: ## Check out pi-gen at the pinned commit.
	scripts/fetch-pi-gen.sh $(FETCH_ARGS)

tree: fetch ## Assemble the tree pi-gen builds the image from.
	scripts/build-tree.sh $(TREE_ARGS)

image: tree ## Build the image with pi-gen in a privileged container.
	scripts/build-image.sh $(IMAGE_ARGS)

test: ## Run the tests (no root, network or container engine needed).
	@for test in $(wildcard tests/test-*.sh); do bash "$$test" || exit 1; done

format-check: ## Check the formatting without modifying files.
	scripts/format-check.sh $(SCRIPTS) $(TEXTS)

lint: ## Analyse the scripts with shellcheck.
	$(SHELLCHECK) -x $(SCRIPTS)

clean: ## Remove the pi-gen checkout, the tree and the images.
	rm -rf build out

help: ## Show the targets and the options.
	@printf 'Usage: make [target] [VARIABLE=value ...]\n\nTargets:\n'
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_-]+:.*## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@printf '\nOptions:\n'
	@printf '  %-14s %s\n' \
		'FETCH_ARGS' 'Options of scripts/fetch-pi-gen.sh for the fetch target.' \
		'TREE_ARGS' 'Options of scripts/build-tree.sh for the tree target.' \
		'IMAGE_ARGS' 'Options of scripts/build-image.sh for the image target.' \
		'SHELLCHECK' 'shellcheck executable (default: shellcheck).'
	@printf '\nThe environment variables of the scripts are listed by their --help.\n'
