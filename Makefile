# Makefile for anukulana — Cyrius reference binary (Type-3 pretrained import).
#
#   make build   — build the binary (src/main.cyr -> build/anukulana)
#   make test    — CPU test suites (tests/tcyr/*.tcyr)
#   make lint / fmt-check / vet / doc  — quality gates (doc: every public fn documented)
#   make bench   — import hot-path benchmarks (tests/anukulana.bcyr; docs/benchmarks.md)
#   make text-gate — gpt2-text vs HF transformers' greedy GPT-2, id for id (needs the
#                    checkpoint with vocab.json + merges.txt beside it)
#   make llama-fidelity — SmolLM2-135M vs the two HF fixtures + batch == decode (1.8.x;
#                    needs ~/models/smollm2-135m with its config.json)
#   make tinyllama-fidelity — the same on TinyLlama-1.1B (~/models/tinyllama-1.1b; ~13 GB RAM)
#   make llama-cross / tinyllama-cross — the GGUF door + both doors bit-identical (needs
#                    model.gguf from tests/oracle/gen_llama_gguf.sh; TinyLlama ~20 GB RAM)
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

# llama HF-fidelity gates (1.8.x): SmolLM2-135M against both committed fixtures, HF in
# float32 (maxrel <= 1e-4) and HF in float64 throughout (maxrel <= 1e-11), plus the
# batch == decode run. Needs the checkpoint staged with its config.json beside it.
LLAMA_MODEL ?= $(HOME)/models/smollm2-135m/model.safetensors
.PHONY: llama-fidelity
llama-fidelity: build
	./build/anukulana llama-oracle $(LLAMA_MODEL) tests/fixtures/llama_oracle_v1.bin
	./build/anukulana llama-oracle $(LLAMA_MODEL) tests/fixtures/llama_oracle_f64_v1.bin --f64
	./build/anukulana llama $(LLAMA_MODEL)

# The llama GGUF door (1.8.x): import + batch == decode through GGUF, and the cross gate
# (both doors' packed params and logits bit-identical). The GGUF comes from llama.cpp's own
# converter: tests/oracle/gen_llama_gguf.sh writes it beside the safetensors.
LLAMA_GGUF ?= $(dir $(LLAMA_MODEL))model.gguf
.PHONY: llama-cross
llama-cross: build
	./build/anukulana llama-gguf $(LLAMA_GGUF)
	./build/anukulana llama-cross $(LLAMA_MODEL) $(LLAMA_GGUF)

# The same three on TinyLlama-1.1B (1.8.x): the untied head at scale, 22 layers, GQA 32/4.
# Needs ~/models/tinyllama-1.1b (4.4 GB) and about 10 GB of free memory (f64 params, 8.8 GB).
TINYLLAMA_MODEL ?= $(HOME)/models/tinyllama-1.1b/model.safetensors
.PHONY: tinyllama-fidelity
tinyllama-fidelity: build
	./build/anukulana llama-oracle $(TINYLLAMA_MODEL) tests/fixtures/tinyllama_oracle_v1.bin
	./build/anukulana llama-oracle $(TINYLLAMA_MODEL) tests/fixtures/tinyllama_oracle_f64_v1.bin --f64
	./build/anukulana llama $(TINYLLAMA_MODEL)

# TinyLlama through both doors. Two imports at once: about 20 GB of memory, so a local
# gate (a 16 GB CI runner cannot hold it).
TINYLLAMA_GGUF ?= $(dir $(TINYLLAMA_MODEL))model.gguf
.PHONY: tinyllama-cross
tinyllama-cross: build
	./build/anukulana llama-gguf $(TINYLLAMA_GGUF)
	./build/anukulana llama-cross $(TINYLLAMA_MODEL) $(TINYLLAMA_GGUF)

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
