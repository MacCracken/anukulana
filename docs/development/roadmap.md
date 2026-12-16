# anukulana — Roadmap (1.x)

> **For an agent picking this up cold.** Read this, `CLAUDE.md` (conventions) and
> `docs/adr/0001-anukulana-scope.md` (scope). anukulana is the Type-3 pretrained-import
> **reference binary**: it consumes tula (format), rupantara (forward), rosnet (tensors) and
> sigil (Ed25519), and does not reinvent them.
>
> **Where it stands (1.10.0, 2026-12-16).** The whole charter is built and gated on the real GPT-2
> checkpoint: import (safetensors and GGUF, bit-identical across both), run, match HF
> (`gpt2-oracle`), adapt (LoRA, QLoRA/NF4) and persist (signed tula files). All seven commands were
> re-proven at the current pin in 1.3.0, and 1.4.0 shipped the tula 1.2–1.6 surface (checked adds,
> signed metadata and provenance, `inspect --pk`, big-file reads, streaming writes). On GitHub, the
> real-weights workflow has run green, and so has the 1.4.0 release, which gates on the `bounds` and
> native `aarch64` CI jobs. 1.5.0 shipped `convert` (a signed tula copy at source precision, both doors
> bit-identical) and `gpt2-load`. 1.5.1 moved onto rupantara 0.6.1: one full-context import serves every
> run length, and all nine real-checkpoint commands pass through it. 1.6.0 and 1.6.1 finished the
> quantized GGUF door: the legacy block types and the K-quants, each matching ggml's own dequantization
> on the real GPT-2 (0 params differing), packed Q8_0 in `convert`, and a manual CI job for the GGUF
> gates. 1.6.2 added text in, text out: `gpt2-text` on akshara 1.3.2's GPT-2 tokenizer, matching
> HF transformers' greedy continuations id for id. 1.7.0 moved onto rupantara 0.7.1 and its public
> layout names, with every real-checkpoint output unchanged. 1.8.0 imports the llama architecture
> through both doors, proven on SmolLM2-135M and TinyLlama-1.1B; 1.8.1 adds quantized llama
> GGUF, LoRA/QLoRA over llama and persistence, and 1.8.2 text in, text out for llama through
> SmolLM2's own tokenizer (see 1.8.x below). 1.8.3 catches the dependencies up (tula 1.13.0, sigil
> 3.14.6): every output unchanged, signed files 2.6–3.8× faster. 1.9.0 keeps Q4_0 and Q4_1 packed
> in `convert` (tula's INT4 / UINT4): a Q4_0 GPT-2 is a 73.1 MB file, not 497.8 MB. 1.10.0 measures
> quantization drift on real text (`qgguf --text`): a token flips almost only where the unquantized
> model was already unsure. The API froze at 1.0.0.
>
> **What is next (after 1.10.0).** The cyrius pin is 6.7.18 and the dependency tags are sigil
> **3.14.6** and tula **1.13.0** (both since 1.8.3, the dependency catch-up), rosnet 1.4.1,
> rupantara **0.7.1** (since 1.7.0) and akshara **1.3.3** (since 1.8.2; `llama-text` needs it).
> sigil 3.14.7 needs cyrius 6.7.21, so it moves with the pin. rupantara 0.7.x
> shipped on 2026-12-15, and it moved the llama-class block ahead of its 1.0, so neither numbered
> line waits on rupantara any more:
>
> 1. **1.7.x, onto rupantara 0.7 → 1.0.** The move onto 0.7.1 and its public layout names shipped
>    in 1.7.0. What is left is to be rupantara's 1.0 consumer gate when it tags `1.0.0-rc.N` (its
>    0.8.x).
> 2. **1.8.x, the llama architecture.** Both doors shipped in 1.8.0 (bites 1.8.a to 1.8.d), and
>    quantized GGUF, LoRA/QLoRA and persistence in 1.8.1 (1.8.e to 1.8.g), and text through
>    SmolLM2's tokenizer (`llama-text`) in 1.8.2 (1.8.h). That closes the planned 1.8.x bites.
>
> anukulana's own 1.x.x work is unblocked too: the bit-identical `lora_adam` hoist and duplicate-name
> detection in safetensors headers. The asks to other repos were filed in their
> `docs/development/issues/` on 2026-11-09 (Gates / relations).
>
> This file lists **remaining work only**. Shipped work is in the [CHANGELOG](../../CHANGELOG.md),
> [`state.md`](state.md) and the audits ([2026-07-04](../audit/2026-07-04-audit.md),
> [2026-11-09](../audit/2026-11-09-audit.md)).

---

## Working agreement

- **Build/test:** `make build` · `make test` · the Cyrius pin and dependency tags are in
  `cyrius.cyml`.
- **Binary layout:** `main()` only in `src/main.cyr`; `src/lib.cyr` is the shared include chain.
  New module → `src/lib.cyr` (order). LSP "undefined" across flat modules is expected; the build is
  authoritative.
- **Definition of done each bite:** `make test` green · `make fmt-check` clean · `make lint` no
  `warn ` (lines ≤ 120) · `make vet` · `make doc` (every public fn documented) · CHANGELOG
  `[Unreleased]` updated.
- **Do NOT bump VERSION or run git** — the maintainer cuts releases.

## Discipline

- Cyrius-native, no BLAS/libc/autodiff. **FD-gate any new gradient.**
- The import is gated by **logit fidelity against the reference implementation**
  (`gpt2-oracle`). Honest negatives are reported, not hidden (4-bit drift, fp32 rounding).
- **Optimizations keep every output bit-identical** (as in 1.2.2), held by an equivalence test.
- **A new foreign-input parser lands with its fuzz rounds in the same cut**, against an image
  flush with an unmapped guard page, and every length or offset is checked wrap-safe before use
  (the 2026-07-04 audit's standing guidance, sharpened by 2026-11-09's).
- **Reproduce a defect on the old code before fixing it**, and pin the fix with a test that fails
  without it.

## Standing decisions

- **The LoRA head adapter is M3's adaptation proof** (user, 2026-07-04). Deeper, per-layer adapters
  need a transformer backward chain. That chain is **attn11's**: attn11 may be patched for arc needs,
  with one exception, **no SIMD work in attn11** (SIMD-shaped needs wait for the toolchain).
- **NF4 import-quantization is anukulana's; QAT-from-scratch is tentib's** (tentib ADR 0001). The
  base NF4 codec is **tula's**; only the superblock-256 double-quantization of the scales is local.
- **Dependencies are consumed, not forked.** A defect in a dependency is reported to its repo with a
  reproduction; anukulana carries at most a documented guard, never a patched copy.

---

## 1.7.x — onto rupantara 0.7 → 1.0

rupantara's 0.7.x settled the API shape its 1.0 freeze will lock. It shipped on 2026-12-15 (0.7.1),
with ADRs 0005–0009 accepted. Each item lands in whichever anukulana minor is current when it is done.

- ✅ **The move onto 0.7.1** (shipped in 1.7.0, 2026-12-15). `[deps.rupantara]` 0.6.1 → 0.7.1. Every
  real-checkpoint output is identical. The three tula files the golden writes differ only in the
  `anukulana.version` they record (identical when built at 1.6.2's version number).
- ✅ **The config descriptor's growth path: no anukulana change** (rupantara ADR 0005). The 8-slot
  descriptor, the 64-byte `cfg` anukulana allocates and the F64 `[8]` it stores in checkpoints are
  untouched. The growth is an opt-in 24-slot extended form behind a marker in slot 7, and
  rupantara's setters refuse a plain descriptor and write nothing past byte 64. **The extended form
  is a 1.8.x question:** a llama checkpoint needs those slots, so 1.8.x decides how a checkpoint
  stores them (additively: a metadata key or a new tensor). No caller-visible size change in
  anukulana's API.
- ✅ **The layout helpers: on the public names** (rupantara ADR 0006; shipped in 1.7.0).
  - All 233 calls to the 29 underscore helpers (`_cfg_*`, `_ru_o_*`, `_p_*`, `_b?`, `_ru_blk_base`)
    now use the public names (`ru_cfg_*`, `ru_o_*`, `ru_p_*`, `ru_p_b?`, `ru_blk_base`). The rename
    was mechanical, matched whole identifiers only, and follows the alias table read from
    rupantara's own source.
  - rupantara keeps the underscore names as aliases through 1.x, so nothing depended on the
    rename. It keeps anukulana off private-looking names in the surface 1.0 freezes.
- ✅ **The allocating entries: no change** (rupantara ADR 0007). `ru_model_fwd`, `ru_model_fwd_n`
  and `ru_model_fwd_row` stay in rupantara's 1.x surface as the one-shot convenience.
  `gpt2-oracle` (3 calls) and `gpt2-cross` (2) call them a bounded number of times, the case
  ADR 0007 keeps them for.
- **Be rupantara's 1.0 consumer gate.** Run the fidelity gate and `gpt2-tula` against each
  `1.0.0-rc.N` (rupantara's 1.0 criterion: "≥1 downstream consumer green on a real model"). The rc
  tags are rupantara's 0.8.x.
- **Acceptance:** anukulana is green on rupantara's release candidate, and each consumer change that
  rupantara's 0.7.x asks for ships in the anukulana release that adopts it.

## 1.8.x — llama-architecture import (unblocked 2026-12-15)

**Goal:** TinyLlama-class models through both doors. The parsers already handle the files; what is
missing is the mapping (the forward shipped in rupantara 0.7.0).

- **From rupantara: shipped in 0.7.0,** ahead of the post-1.0 "architecture breadth" it had
  scheduled. Its model entries run RMSNorm at any eps, RoPE at any base, the SwiGLU MLP, an untied
  head, QK-norm and the gate from the extended descriptor (`ru_cfg_slots()`, `ru_cfg_init_ext`, six
  setters), over MHA/GQA/MQA. The forward is bit-identical to attn11's modern block, which attn11's
  own `test_rupantara_parity` re-proves against its `model_forward`.
- **What the importer must do** (rupantara's resolution of attn11's issue):
  - allocate `ru_cfg_slots()` i64 for a llama `cfg`;
  - permute Hugging Face Wq / Wk rows from the half-split ("rotate_half") form to the interleaved
    pairs rupantara rotates;
  - write zeros into the bias slots and RMSNorm's beta slots, which rupantara keeps;
  - leave out `pos_emb`, which the RoPE layout does not have.
- **anukulana side:** a llama mapping for GGUF (`llama.*` KVs, `blk.N.*`) and for HF safetensors
  (`model.layers.N.*`, with the config taken from `config.json` beside it). Add a committed fidelity
  fixture for a small llama-architecture checkpoint, generated once, as `gen_fixture.py` was.
- **Memory:** f64 params are 8 bytes per weight (8.8 GB at 1.1B). That fits a large machine but
  motivates the 2.0 item below. NF4 checkpoints of this class fit tula's normal writer.
- **Acceptance:** argmax-exact against the reference on the fixture; batch == decode; LoRA/QLoRA
  adapt over the import.

**Decisions** (2026-12-15):
- **The fidelity checkpoint is SmolLM2-135M** (`HuggingFaceTB/SmolLM2-135M`, Apache-2.0, revision
  `93efa2f`, bf16, 269 MB).
  - **Why it:** it is `LlamaForCausalLM` and small enough for a quick gate, and it exercises GQA
    (9 query heads over 3 K/V heads), a non-default RoPE base (100000), the Hugging Face half-split
    RoPE layout (`rope_interleaved: false`) and a tied head.
  - **Its tokenizer** is a byte-level BPE in GPT-2's file format (`vocab.json` + `merges.txt`).
- **The scale and untied-head checkpoint is TinyLlama-1.1B** (`TinyLlama/TinyLlama-1.1B-intermediate-
  step-1431k-3T`, the base model, f32, 4.4 GB). It has an untied head, base 10000, GQA 32/4 and
  22 layers; its params are 8.8 GB in f64.
- **Staging:** both live under `~/models/<name>/` at a pinned revision, sha256-checked, as GPT-2
  does.
- **The fixture** is `tests/fixtures/llama_oracle_v1.bin`, the `ANUKFIX1` format unchanged, written by
  `tests/oracle/gen_llama_fixture.py` in a disposable venv. HF loads the model in float32, over the
  same bf16 → f32 weights anukulana widens to f64.
- **The HF door's mapping:**
  - **Transposes:** HF `nn.Linear` stores `[out, in]` and rupantara computes `x @ W` with
    `W[in, out]`, so every projection is transposed. The embedding and the head are `[V, C]` on
    both sides.
  - **The RoPE permutation:** output column `h·hd + 2i + p` of Wq (Wk) takes HF row
    `h·hd + p·hd/2 + i`, the inverse of HF's `convert_llama_weights_to_hf.py` permutation.
  - **Config:** read from `config.json` beside the weights; nothing is inferred from shapes alone.

**Bites:**

| Bite | Content |
|---|---|
| 1.8.a ✅ 1.8.0 | Stage SmolLM2-135M; generate and commit the HF fixture (two: HF in float32, and HF in float64 throughout) |
| 1.8.b ✅ 1.8.0 | The HF safetensors door: `config.json`, the extended `cfg`, the pack (transpose, RoPE permutation, zero biases, tied or untied head); `llama` (import + batch == decode) and `llama-oracle` (the fixture gate); a synthetic tiny-llama test whose permutation is checked against an in-test half-split forward |
| 1.8.c ✅ 1.8.0 | TinyLlama-1.1B: the untied head and the scale run; argmax-exact on its own fixture (two, as for SmolLM2) |
| 1.8.d ✅ 1.8.0 | The GGUF door: `llama.*` KVs and `blk.N.*` (GGUF stores Meta's interleaved layout, so no permutation); `llama-gguf`, and `llama-cross` (both doors bit-identical) |
| 1.8.e ✅ 1.8.1 | Quantized llama GGUF through the existing dequantizers, with the drift report (`llama-qgguf`; every file == ggml's own dequantization) |
| 1.8.f ✅ 1.8.1 | LoRA and QLoRA over a llama import (`llama-lora`, `llama-qlora`: the head adapter, 8/8 on SmolLM2 and TinyLlama) |
| 1.8.g ✅ 1.8.1 | Persistence: `convert` and a `llama-load`, the extended `cfg` stored additively (layout `hf-llama`: HF names and Q/K row order at source precision, Q8_0 packed; `cfg` F64 [8] + `cfg.ext` F64 [16], slots 8..23 by meaning) |
| 1.8.h ✅ 1.8.2 | Text: SmolLM2's tokenizer through akshara's GPT-2-format loader. Its pre-tokenizer did not match (digits split one by one first, and 21 bytes have no token), so akshara 1.3.3 gained `gpt2_tok_encode_digits` and `gpt2_tok_load_partial`; `llama-text` reads `tokenizer.json` and reproduces HF's greedy SmolLM2 id for id through both doors |

## Packed 4-bit `convert` (1.9.0)

**Why.** `convert` keeps Q8_0 packed (1.6.1) but writes every other block type as exact F32, so a
Q4_0 GPT-2 is a 497.8 MB file, signed and verified at that size. tula 1.13.0 (declared since 1.8.3)
has INT4 (ADR 0011) and UINT4 with a `.min` sidecar (ADR 0015), which answer anukulana's
2026-11-09 request.

**Governing decisions:**
- **Q4_0 → INT4.** The code is `q − 8` (the nibble `q XOR 8`), with an F16 `<name>.scale`;
  value = code × d.
- **Q4_1 → UINT4.** The code is `q`, with an F16 `<name>.scale` (d) and an F16 `<name>.min` (m);
  value = q × d + m, rounded to f32 as ggml does.
- **Codes in HF element order, in tula's layout** (element 2k in byte k's low nibble), so a ggml
  block's byte-j pairing of elements j and j + 16 is laid out again. The sidecars take Q8_0's
  shapes: `[d0/32, d1]` for a transposed Conv1D weight, `[d0, d1/32]` for a row-major matrix (an
  embedding, every llama matrix), `[d0/32]` for a vector.
- **Scales and minimums stay F16**, as the GGUF stores them: anukulana's Q8_0 convention, which
  ADR 0011 allows. tula's own unpack helpers take f64 scales and are not used. The reader decodes
  with the GGUF door's arithmetic (`_gg_deq_q4`), so a converted file loads bit-identical to the
  GGUF import.
- **Q5_0 / Q5_1** (tula has no 5-bit dtype) **and the K-quants** (two-level scales) stay exact
  F32.
- **`anukulana.packed` lists every packed type.** The reader refuses an INT4 or UINT4 tensor
  without its F16 sidecars of a valid shape, and a UINT4 whose `.scale` and `.min` shapes differ.

**Bites:**

| Bite | Content |
|---|---|
| P4.a ✅ 1.9.0 | The reader: `anuk_tula_read_f64_range` decodes INT4 + `.scale` and UINT4 + `.scale` + `.min`; hand-built files in all three shapes, and every refusal |
| P4.b ✅ 1.9.0 | GPT-2 `convert`: Q4_0 and Q4_1 packed (both orders, and vectors); pack-order tests against the GGUF reader with a different scale and min per block; the round trip onto the GGUF import |
| P4.c ✅ 1.9.0 | llama `convert`: the same through `_ll_spec`'s rows (HF's Q/K row order), in `llama.tcyr` |
| P4.d ✅ 1.9.0 | Real weights: GPT-2's and SmolLM2's Q4_0 and Q4_1 converted, each reload bit-identical to its GGUF import; file sizes and convert / load times; `make` and CI coverage |
| P4.e ✅ 1.9.0 | Docs: `api.md`'s convert section, CHANGELOG, benchmarks, registries |

## Quantization drift on text (1.10.0)

**Why.** `gpt2-qgguf --fixture` measures argmax agreement over 48 positions, but they are integer
patterns, and 38 of them have a top-2 margin under 1 logit, so a near-tie decides most of them.
The text fixtures (`gpt2_text_v1.tsv`, `llama_text_v1.tsv`) are real prompts with HF's greedy
continuations, which the unquantized imports reproduce id for id. It is also the first experiment
of the landscape review's "knowing when it does not know" direction: are a quantized model's
disagreements concentrated where the reference itself is unsure?

**Governing decisions:**
- **Ids only.** A fixture line gives a prompt's ids and its continuation's ids, so no tokenizer
  runs. Its sequence is the prompt plus the continuation.
- **The reference must reproduce the fixture first.** Its argmax at every continuation position
  must be the fixture's next id; otherwise the fixture is not this model's, and the run is refused.
- **Teacher-forced, per position** (each continuation token, predicted from the reference
  sequence):
  - top-1 agreement of the quantized model with the reference;
  - KL(reference ‖ quantized) of the next-token distributions, in nats, softmax in f64;
  - agreement bucketed by the reference's own top-2 margin: under 0.5, 0.5 to 2, and 2 logits
    or more.
- **Free-running:** the quantized model's own greedy continuation from the prompt, as many tokens
  as the fixture's. Reported: the matching prefix per prompt, and how many prompts match in full.
- **Reported, not gated**, like the rest of `qgguf`'s drift. Only the fixture check refuses.

**Bites:**

| Bite | Content |
|---|---|
| QT.a ✅ 1.10.0 | The fixture reader (`anuk_text_fixture`) and the measure (`anuk_text_drift`), unit-tested on small random models: identical models agree everywhere with KL 0, a perturbed one does not, a fixture its reference does not reproduce is refused, malformed lines are refused |
| QT.b ✅ 1.10.0 | `--text <fixture.tsv>` on `gpt2-qgguf` and `llama-qgguf`, beside `--fixture` |
| QT.c ✅ 1.10.0 | Real weights: every quantized GPT-2 and SmolLM2 file over its text fixture; the table |
| QT.d ✅ 1.10.0 | `make` and CI, and the docs: `api.md`, CHANGELOG, benchmarks, the landscape review's §8 |

## 1.x.x — later (unscheduled, demand-gated)

- **The head-adapter training step: about 30 ms, 24 s for 800 steps** (1.3.0 profile, T=8, C=768,
  V=50257, r=8), so it is now most of `gpt2-lora` (26.6 s), `gpt2-qlora` and `gpt2-tula`. It is about
  2.6× slower per step than at 1.0, from the toolchain and dependency moves, not anukulana code. The two
  biggest pieces:
  - `ru_softmax_fwd` over the 402k logits, 10.0 ms. 58 % of it is the cyrius `f64_exp` builtin (x87
    on x86_64, 14.5 ns per call, re-measured 2026-11-09), not a ganita function, as this file said
    before. Filed with rupantara
    (`docs/development/issues/2026-11-09-anukulana-softmax-exp-cost.md`). A faster `exp` changes
    bits, so it needs rupantara's parity decision first.
  - `lora_adam` on B (402k params), 9.1 ms. This one is anukulana's. Bit-identical first: hoist the
    per-element `1 − β` subtractions out of the loop. Dividing by the bias corrections through a
    reciprocal would change bits, so it isn't allowed under the Discipline rule.

  (NF4 quantization, the 1.0 hot spot at about 25 s, is now about 4.7 s in tula 1.6.1's codec: no
  longer the bottleneck.)
- **Per-layer LoRA adapters** — consumes attn11's backward chain (see Standing decisions).
- **A packed quantized forward** (dequantize inside the matmul). Needs quantized linears in rosnet;
  until then quantized weights widen at load.
- **Big-file signing speed** is bound by sigil's SHA-512 (about 19 MB/s; SHA-256 runs at 319 MB/s).
  That is sigil's to fix; anukulana benefits with no change. It is what makes `convert` take about
  80 s and `gpt2-load` about 28 s on GPT-2 small (sign ~54 s, verify ~27 s for ~500 MB). Filed:
  `sigil/docs/development/issues/2026-11-09-anukulana-sha512-throughput-bounds-big-file-signing.md`.
- **A digest-pinned load for converted files** — ⚠ the maintainer's call, because it changes the trust
  model. For example, `gpt2-load --sha256 <hex>` would accept the file on a caller-pinned SHA-256
  (about 1.6 s at sigil's SHA-NI speed) printed at convert time, instead of verifying the Ed25519
  signature every run. Today every load verifies.
- **Duplicate tensor names in a safetensors header.** The first match wins today. Detecting duplicates
  needs a hash index to stay linear on hostile headers.
- **Pin CI's cyrius installer to the release** instead of `main`: an ecosystem-wide decision.
- **Schedule `realweights.yml`.** It is manual today, because each uncached run fetches the 548 MB
  checkpoint. Adding a `schedule:` trigger (the workflow's header shows one) is the maintainer's call.

## 2.0.0 — backlog (only what 1.x can't carry)

A 2.0 breaks the frozen surface (`docs/api.md`, `STABILITY.md`), so it collects only changes with no
additive path. Nothing here is scheduled.

- **Source-precision (or f32) packed params.** Every import entry returns an f64 buffer by contract:
  1 GB at 124M params, 8.8 GB at 1.1B. Needs f32 paths in rupantara and rosnet first.
- ~~**A larger caller-owned config,** if rupantara's descriptor grows and no compatible path exists.~~
  **Not needed:** rupantara ADR 0005 grows it compatibly. The 8-slot `cfg` is unchanged, and a
  llama `cfg` uses the opt-in extended form (see 1.7.x).
- **Architecture-generic entry points** (`anuk_import(path, arch, …)` and one `import`-style CLI)
  replacing the GPT-2-named functions and commands. Add them alongside, as aliases, through 1.x once a
  second architecture exists (1.8.x); only removing the old names is 2.0.
- **Checkpoint layout v2:** the config and provenance in tula metadata only, retiring the frozen
  `"cfg"` F64 tensor, and an adapter layout for per-layer adapters if the 1.x names can't extend
  additively.

---

## Gates / relations

- **Dependencies** (all released; tags in `cyrius.cyml`): tula · rupantara · rosnet · sigil ·
  akshara (its GPT-2 profile, for `gpt2-text`) · stdlib bayan / math / ganita / unicode.
- **Upstream gates on this plan:**
  - rupantara 0.8 / 1.0, its release candidates (1.7.x); 0.7 is met (0.7.1, 2026-12-15);
  - ~~rupantara's architecture breadth, after its 1.0 (1.8.x)~~: met early, in 0.7.0;
  - tula 1.8 int4 (1.x.x, the 4-bit half of `convert`);
  - rosnet, quantized linears (1.x.x).

  Larger models will want rosnet's mabda GPU profile (deferred).
- **Outstanding cross-repo asks addressed to anukulana:**
  - rupantara: be its 1.0 consumer gate (1.7.x).
  - Met: rupantara's "drop the repack" (1.5.1, on 0.6.1). Also 1.2.2's decode on
    `ru_model_fwd_row_s` with `RU_ERR_*` checked, and the move off rupantara 0.4.2.
  - Met: tula's two asks. The real-weights gate runs in CI (`realweights.yml`, 1.3.0, green on
    GitHub), and its 1.2–1.6 calls are adopted (1.4.0).
- **Requests anukulana filed with other repos** (2026-11-09, the maintainer's go), each in that
  repo's `docs/development/issues/`, open unless marked:
  - **sigil:** `2026-11-09-anukulana-sha512-throughput-bounds-big-file-signing.md`. SHA-512 at
    about 19 MB/s, with the `convert` and `gpt2-load` numbers (1.x.x).
  - **rupantara:** `2026-11-09-anukulana-softmax-exp-cost.md`. `ru_softmax_fwd` over GPT-2's
    vocabulary is 10.1 ms per call, 58 % of it the `f64_exp` builtin (1.x.x). The `exp` is the
    cyrius builtin, not ganita's, so nothing was filed with ganita. **Resolved** in rupantara 0.6.2
    (2026-12-15): the builtin stays, its cost is recorded, and the softmax is 5.6 % faster, bit for
    bit; a faster `exp` is on rupantara's backlog.
  - **rupantara:** `2026-11-09-anukulana-uses-29-layout-helpers.md`. The 29 helpers, and what
    anukulana needs from the config growth path (1.7.x). **Resolved** in rupantara 0.6.2 and 0.7.0
    (ADRs 0005 and 0006); anukulana moved onto the public names (1.7.0).
  - **akshara:** `2026-11-09-anukulana-gpt2-pretrained-vocabulary.md`. **Resolved** in akshara
    1.3.2 (2026-12-12) and wired here as `gpt2-text` (1.6.2).
  - **tula:** `2026-11-09-anukulana-per-block-int8-scale-sidecar.md`. The INT8 + F16 `.scale`
    convention in use since 1.6.1, and what anukulana would want from the 1.8 int4 ADR. tula had
    no issues folder; this filing starts one.
- **Boundary:** training/backward → attn11 · QAT → tentib · the format → tula · the forward →
  rupantara · sampling beyond greedy → the Type-2 reference. Rotation-PTQ and one-shot sparsity stay
  research-watch.
- **Ecosystem:** gap #1's importer — the AGNOS planning docs `type3-weight-import.md` +
  `software-port-path.md`.
