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
#   make llama-adapt / tinyllama-adapt — llama-lora + llama-qlora (TinyLlama's QLoRA ~19 GB RAM)
#   make llama-persist — convert SmolLM2 (both doors; Q8_0, Q4_0, Q4_1 packed) to tula + llama-load each
#   make llama-text — llama-text vs HF's greedy SmolLM2, id for id, both doors (tokenizer.json
#                    beside the model; model.gguf from tests/oracle/gen_llama_gguf.sh)
#   make llama-qgguf — quantized llama GGUF == ggml's dequantization, + drift (needs the files
#                    tests/oracle/gen_llama_quants.sh --oracle writes; LLAMA_QWORK = its work dir)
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

# Quantized llama GGUF (1.8.x): for each of the ten files tests/oracle/gen_llama_quants.sh
# writes beside $(LLAMA_MODEL), its import must equal ggml's own F32 dequantization of it
# (the --oracle files in $(LLAMA_QWORK)) with 0 params differing; then the drift against the
# original weights and HF's fixture argmax is reported, not gated. Each run's output is kept
# in build/llama-qgguf.out (overwritten each time).
LLAMA_QWORK ?= /tmp/llama-work
LLAMA_QTYPES = q8_0 q5_1 q5_0 q4_1 q4_0 q2_k q3_k_m q4_k_m q5_k_m q6_k
.PHONY: llama-qgguf
llama-qgguf: build
	@d=$$(dirname $(LLAMA_MODEL)); out=build/llama-qgguf.out; \
	for t in $(LLAMA_QTYPES); do \
	  ./build/anukulana llama-qgguf $(LLAMA_QWORK)/model-$$t-ggml-f32.gguf $$d/model-$$t.gguf > $$out 2>&1 || \
	    { cat $$out; echo "llama-qgguf: $$t failed against ggml's dequantization"; exit 1; }; \
	  grep -q 'differing 0,' $$out || { cat $$out; echo "llama-qgguf: $$t differs from ggml"; exit 1; }; \
	  echo "$$t: == ggml's dequantization ($$(grep -o 'params [0-9]*, differing 0' $$out))"; \
	  ./build/anukulana llama-qgguf $(LLAMA_MODEL) $$d/model-$$t.gguf \
	    --fixture tests/fixtures/llama_oracle_v1.bin --text tests/fixtures/llama_text_v1.tsv \
	    > $$out 2>&1 || { cat $$out; exit 1; }; \
	  grep -E '^(weights vs|fixture|text)' $$out | sed "s/^/  $$t /"; \
	done

# LoRA and QLoRA over a llama import (1.8.x): the head adapter must adapt 8/8 over the frozen
# base and over its NF4-quantized copy, after the frozen features x head equal rupantara's own
# forward bit for bit.
.PHONY: llama-adapt
llama-adapt: build
	./build/anukulana llama-lora $(LLAMA_MODEL)
	./build/anukulana llama-qlora $(LLAMA_MODEL)

# Persistence (1.8.x): convert SmolLM2 from both doors (and its Q8_0, Q4_0 and Q4_1 GGUFs, kept
# packed, when present) into signed tula files under build/ (overwritten each run); each
# convert requires its reload bit-identical to the direct import, and llama-load runs each file.
LLAMA_PACKED ?= q8_0 q4_0 q4_1
.PHONY: llama-persist
llama-persist: build
	./build/anukulana convert $(LLAMA_MODEL) build/llama-st.tula
	./build/anukulana llama-load build/llama-st.tula
	./build/anukulana convert $(LLAMA_GGUF) build/llama-gg.tula
	./build/anukulana llama-load build/llama-gg.tula
	@for q in $(LLAMA_PACKED); do f=$(dir $(LLAMA_MODEL))model-$$q.gguf; \
	  if [ -f $$f ]; then ./build/anukulana convert $$f build/llama-$$q.tula && \
	  ./build/anukulana llama-load build/llama-$$q.tula || exit 1; fi; done

# Text in, text out on llama (1.8.x): llama-text through SmolLM2's tokenizer.json must reproduce
# HF transformers' greedy continuations of tests/fixtures/llama_text_v1.tsv, id for id, through
# the safetensors door and the GGUF door.
LLAMA_TEXT_FIXTURE ?= tests/fixtures/llama_text_v1.tsv
.PHONY: llama-text
llama-text: build
	tests/oracle/text_gate.sh build/anukulana $(LLAMA_MODEL) $(LLAMA_TEXT_FIXTURE) llama-text
	tests/oracle/text_gate.sh build/anukulana $(LLAMA_GGUF) $(LLAMA_TEXT_FIXTURE) llama-text

# The same three on TinyLlama-1.1B (1.8.x): the untied head at scale, 22 layers, GQA 32/4.
# Needs ~/models/tinyllama-1.1b (4.4 GB) and about 10 GB of free memory (f64 params, 8.8 GB).
TINYLLAMA_MODEL ?= $(HOME)/models/tinyllama-1.1b/model.safetensors
.PHONY: tinyllama-fidelity
tinyllama-fidelity: build
	./build/anukulana llama-oracle $(TINYLLAMA_MODEL) tests/fixtures/tinyllama_oracle_v1.bin
	./build/anukulana llama-oracle $(TINYLLAMA_MODEL) tests/fixtures/tinyllama_oracle_f64_v1.bin --f64
	./build/anukulana llama $(TINYLLAMA_MODEL)

# LoRA / QLoRA over TinyLlama (its untied head). QLoRA holds the f64 base and its NF4 copy at
# once, about 19 GB, so a local gate; llama-lora alone fits a CI runner.
.PHONY: tinyllama-adapt
tinyllama-adapt: build
	./build/anukulana llama-lora $(TINYLLAMA_MODEL)
	./build/anukulana llama-qlora $(TINYLLAMA_MODEL)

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
