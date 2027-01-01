# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>

SHELL := bash
SCRIPTS := $(wildcard scripts/*.sh tests/*.sh)

.PHONY: all help fetch

all: ## Check the syntax of every script (default target).
	@for script in $(SCRIPTS); do bash -n "$$script" || exit 1; done
	@echo "syntax ok: $(words $(SCRIPTS)) scripts"

fetch: ## Check out pi-gen at the pinned commit.
	scripts/fetch-pi-gen.sh $(FETCH_ARGS)

help: ## Show the targets and the options.
	@printf 'Usage: make [target] [VARIABLE=value ...]\n\nTargets:\n'
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_-]+:.*## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@printf '\nOptions:\n'
	@printf '  %-14s %s\n' \
		'FETCH_ARGS' 'Options of scripts/fetch-pi-gen.sh for the fetch target.'
	@printf '\nThe environment variables of the scripts are listed by their --help.\n'
