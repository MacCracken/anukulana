# Makefile for anukulana — Cyrius reference binary (Type-3 pretrained import).
#
#   make build   — build the binary (src/main.cyr -> build/anukulana)
#   make test    — CPU test suites (tests/tcyr/*.tcyr)
#   make lint / fmt-check / vet / doc  — quality gates (doc: every public fn documented)
#   make bench   — import hot-path benchmarks (tests/anukulana.bcyr; docs/benchmarks.md)
#   make text-gate — gpt2-text vs HF transformers' greedy GPT-2, id for id (needs the
#                    checkpoint with vocab.json + merges.txt beside it)
#   make clean   — scrub build/

CYRIUS ?= cyrius

.PHONY: check-lib-wiring
check-lib-wiring:
	@if [ -L lib ]; then \
		echo "ERROR: lib/ is a symlink ($$(readlink lib)). Fix: rm lib && cyrius deps"; \
		exit 1; \
	fi

.PHONY: build
build: check-lib-wiring
	@mkdir -p build
	CYRIUS_DCE=1 $(CYRIUS) build src/main.cyr build/anukulana
	@echo "binary: $$(wc -c < build/anukulana) bytes"

.PHONY: test
test: check-lib-wiring
	@for f in tests/tcyr/*.tcyr; do $(CYRIUS) test "$$f" || exit 1; done

# HF-fidelity gate (M2): imported GPT-2 forward vs the committed HF-logits fixture.
# Needs the real checkpoint staged (default ~/models/gpt2/model.safetensors).
GPT2_MODEL ?= $(HOME)/models/gpt2/model.safetensors
.PHONY: fidelity
fidelity: build
	./build/anukulana gpt2-oracle $(GPT2_MODEL) tests/fixtures/gpt2_oracle_v1.bin

# Text in, text out: `gpt2-text` must reproduce HF transformers' greedy continuations of
# the fixture's prompts id for id. Needs vocab.json + merges.txt beside $(GPT2_MODEL).
.PHONY: text-gate
text-gate: build
	tests/oracle/text_gate.sh build/anukulana $(GPT2_MODEL)

.PHONY: lint
lint:
	@fail=0; \
	for f in src/*.cyr tests/tcyr/*.tcyr tests/common.cyr tests/anukulana.bcyr; do \
		out=$$($(CYRIUS) lint $$f 2>&1); echo "$$out"; \
		echo "$$out" | grep -qE '^\s*warn ' && fail=1; \
	done; \
	[ $$fail -eq 0 ] || { echo "lint: warnings present"; exit 1; }

.PHONY: fmt-check
fmt-check:
	@fail=0; \
	for f in src/*.cyr tests/tcyr/*.tcyr tests/common.cyr tests/anukulana.bcyr; do \
		if ! $(CYRIUS) fmt $$f --check > /dev/null 2>&1; then \
			echo "needs fmt: $$f"; fail=1; \
		fi; \
	done; \
	[ $$fail -eq 0 ] || { echo "fmt: drift detected"; exit 1; }

.PHONY: vet
vet:
	$(CYRIUS) vet src/main.cyr

.PHONY: doc
doc:
	$(CYRIUS) doc --check src/*.cyr

.PHONY: bench
bench: check-lib-wiring
	$(CYRIUS) bench tests/anukulana.bcyr

.PHONY: clean
clean:
	rm -rf build/
