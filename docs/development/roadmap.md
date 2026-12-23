# anukulana — Roadmap (1.x)

> **For an agent picking this up cold.** Read this, `CLAUDE.md` (conventions) and
> `docs/adr/0001-anukulana-scope.md` (scope). anukulana is the Type-3 pretrained-import
> **reference binary**: it consumes tula (format), rupantara (forward), rosnet (tensors) and
> sigil (Ed25519), and does not reinvent them.
>
> This file lists **remaining work only**. Shipped work is in the [CHANGELOG](../../CHANGELOG.md),
> where things stand now is in [`state.md`](state.md), the speeds are in
> [`benchmarks.md`](../benchmarks.md), and the audits are [2026-07-04](../audit/2026-07-04-audit.md) and
> [2026-11-09](../audit/2026-11-09-audit.md). The API froze at 1.0.0 (`STABILITY.md`), so everything
> here is additive except the 2.0 backlog.

**In one paragraph.** GPT-2 and the llama architecture import through both doors (safetensors and
GGUF), run, match the reference, adapt (LoRA, QLoRA) and persist as signed tula files. The real
checkpoints it has run are GPT-2-small, SmolLM2-135M and TinyLlama-1.1B. What is next is newer models
of the same shape, then Qwen.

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

## Notes for importing another model

What 1.8.x settled, kept because every new architecture meets it again (details in `docs/api.md`):

- **Transposes.** HF `nn.Linear` stores `[out, in]`, and rupantara computes `x @ W` with `W[in, out]`,
  so every projection is transposed. The embedding and the head are `[V, C]` on both sides.
- **The RoPE permutation.** Hugging Face stores Q and K rows in the half-split form; rupantara rotates
  interleaved pairs. HF row `h·hd + p·hd/2 + i` goes to column `h·hd + 2i + p` (`_llama_col`). A llama
  GGUF is already interleaved. Not every architecture's GGUF is.
- **Slots with nothing to load** are written as 0: the biases, and RMSNorm's beta. Under RoPE there is
  no `pos_emb`.
- **The config** comes from `config.json` beside the weights, or from the GGUF's keys. Nothing is
  inferred from shapes alone, and an unknown setting is refused with its name.
- **Checkpoints** live under `~/models/<name>/` at a pinned revision, checked by SHA-256.
- **Fixtures** are written once by `tests/oracle/gen_llama_fixture.py` in a disposable venv, in the
  `ANUKFIX1` format: one from HF in float32 (gate 1e-4) and one in float64 (`--f64`, gate 1e-11).

---

## Start here

### 1. Read BF16 tensors in GGUF files

**Wrong today.** Every model named below is published in BF16, and so are their unquantized GGUF files.
The GGUF door refuses BF16 (ggml type 30). The safetensors door already reads it. An example is
[Qwen3-0.6B-BF16.gguf](https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-BF16.gguf):
197 BF16 tensors and 113 F32.

**Approach.** Reuse `_st_widen_bf16` (`src/safetensors.cyr`), so both doors share one widening rule.

- `src/gguf.cyr`: a `GG_T_BF16` constant (30); one element per block in `_gg_blk_elems`, two bytes in
  `_gg_blk_bytes`; the widening dispatch in `gg_read_f64_range`; `gg_type_name`; the header comment.
- `src/convert.cyr`: `_cv_dtype_gg` returns `TULA_DT_BF16`.
- **The element size.** The GGUF loops in `src/convert.cyr` and `src/llama_tula.cyr` set `esz = 2` for
  F16 only. Without the same line for BF16, `convert` reads twice the tensor and runs past the file. The
  prototype failed exactly there.
- **Two tests** use type 30 as "a type the reader lacks", in `tests/tcyr/convert.tcyr` and
  `tests/tcyr/llama.tcyr`. Give them another type, such as 16.
- BF16 in the synthetic image and in the fuzz rounds, in the same cut.

**First step.** The reader change, with a test that all 65,536 BF16 patterns widen to the same bits
through both doors, NaNs included.

**Tried** (scratch copy, 2026-12-22): SmolLM2-135M as a BF16 GGUF against its safetensors file. 0 of
134,659,584 parameters and 0 of 393,216 logits differ, and `convert` reloads bit-identical once the
element size is right. The `llama-quantize` built in `~/models/gpt2-kq-work` makes that GGUF from
SmolLM2's `model.gguf` in seconds.

**Done when** the 65,536-pattern test passes, `llama-cross` reports 0 differing on that pair, and
`convert` keeps the tensors as BF16 and reloads them bit-identical.

### 2. Prove the llama import on current models

**Wrong today.** The newest checkpoint the llama import has run is from 2024. Two models should load
with no code change, because their `config.json` files pass `anuk_llama_cfg` today (checked
2026-12-22). Neither has been run on its real weights.

- **SmolLM2-360M** (`HuggingFaceTB/SmolLM2-360M`, revision `f8027fd0eaee`,
  [config](https://huggingface.co/HuggingFaceTB/SmolLM2-360M/resolve/main/config.json)). The 135M's
  architecture, with a byte-identical tokenizer file. 0.72 GB on disk, 2.9 GB as f64.
- **MiniCPM5-2B** (`openbmb/MiniCPM5-2B`, revision `d51d4c66ed66`,
  [config](https://huggingface.co/openbmb/MiniCPM5-2B/resolve/main/config.json)). Width 2048, 16 heads,
  2 K/V heads, 42 layers, vocabulary 130,560, untied head. 5.03 GB on disk, 20.1 GB as f64.

Both are Apache-2.0 and BF16. The revisions are those of 2026-12-22.

**First step.** SmolLM2-360M: stage it, write its two fixtures, then run `llama`, `llama-oracle` and
`llama-text`. MiniCPM5-2B comes after it. Its weights are in `model-00000-of-00001.safetensors`, so pass
that path. Note both models and revisions in `gen_llama_fixture.py`'s text.

**Watch the memory** (59 GB here). `llama` and `llama-oracle` hold one copy of the parameters, 20 GB for
MiniCPM5-2B. The float64 reference in Python needs about another 20 GB, so don't run them together.
`llama-cross` holds two copies, 40 GB, which is tight. `llama` also reserves its scratch and KV cache for
the model's full context. For MiniCPM5-2B (131,072 positions) that is 30.6 and 22.5 GB of address space
(computed), of which it touches little. This machine grants it. A machine whose RAM and swap together are
smaller than the larger one refuses it, and `llama` then says "forward rejected the input".

**Done when** every argmax equals the reference's, the last row is within the 1e-11 gate, decode equals
batch, and `docs/benchmarks.md` has peak memory and time. If a file is refused, the message names the
reason and that reason becomes an item here. Give the memory and time to rosnet's quantized and f32
item; it has only estimates today.

### 3. Import the Qwen2.5 and Qwen3 dense models

**Wrong today.** Every Qwen model is refused. Both of these are Apache-2.0, and rupantara 1.0.0 already
runs everything they need (attention biases, QK-norm, a tied or untied head), so this is mapping work
only.

**Approach.** Three cuts:

1. **[Qwen2.5-0.5B](https://huggingface.co/Qwen/Qwen2.5-0.5B/resolve/main/config.json) from
   safetensors** (revision `060db6499f32`). Width 896, 14 heads, 2 K/V heads, 24 layers, tied head, one
   file. It has Q, K and V biases and no O bias, which is written as 0.
2. **[Qwen3-1.7B](https://huggingface.co/Qwen/Qwen3-1.7B/resolve/main/config.json) from safetensors**
   (revision `70d244cc86cc`). Width 2048, 16 heads, head dimension 128 (which is width over heads), 28
   layers, QK-norm. It comes in two files, so this cut adds `model.safetensors.index.json`: `st_open` and
   the import read one file today.
3. **Both through the GGUF door.** Unquantized Qwen GGUF files need item 1.

**First step.** Split `anuk_llama_cfg` into the shared checks and a small table per architecture: which
biases are allowed, whether QK-norm is on, and the default for a tied head. Add `qwen2`: it needs the
config's `attn_bias` (0 for llama), and `_llama_pack_src` has to fill the bias slots that setting adds.
Then prove the first trap below: leave the bias unpermuted and see the fixture fail.

**Traps, found in the real files and in llama.cpp's source:**

- **Q and K biases and the QK-norm gains take the same permutation as the Q and K rows**
  (`_llama_col`).
- **Qwen's GGUF files are not permuted; llama's are.** So the GGUF door has to permute for Qwen only.
  In llama.cpp the two families use different rotary layouts (`src/llama-model.cpp`), and its Qwen
  converter does no permutation (`conversion/qwen.py`). A copy of its source is in
  `~/models/gpt2-kq-work/llama.cpp`.
- **Qwen3-1.7B says its head is tied, but its files hold a separate one.** They have 2,031,739,904
  values where a tied model has 1,720,574,976, and the difference is one 151,936 × 2,048 matrix. Compare
  it with the embedding and refuse a mismatch. Qwen3-0.6B stores a separate `lm_head.weight` too.
- **Settings.** Refuse `use_sliding_window: true`. Accept a missing `attention_bias` for `qwen2`.
- **GGUF keys are `qwen2.*` and `qwen3.*`,** and `anuk_llama_gg_cfg` (`src/llama.cyr`) has its own
  refusal of biases, beside `anuk_llama_cfg`'s.
- **The fixture script knows only llama.** `load_f64` in `tests/oracle/gen_llama_fixture.py` replaces
  three float32 steps (the norm, the softmax and the rotary table) in transformers' `modeling_llama`, and
  loads `LlamaForCausalLM`. Qwen2 and Qwen3 have modules of their own. Without the same replacements
  there, the reference is not fully float64, and the 1e-11 gate would fail through no fault of the import.
- **`convert` and `llama-load` know only llama.** `_ll_spec` (`src/llama_tula.cyr`) lists llama's tensors,
  `_ll_load` refuses QK-norm and biases, and `convert` sends every source that is not llama to the GPT-2
  converter. Extend them in this item, or refuse a Qwen source in `convert` with a message that says so.

**With it: architecture-neutral entry points,** `anuk_import(path, arch, …)` and one `import` command,
beside the GPT-2-named and llama-named ones. This item waited for a second architecture, which 1.8.0
brought. Removing the old names stays in the 2.0 backlog.

**Done when:**

- both models pass their float64 fixtures from safetensors, and `llama-cross` finds the GGUF door
  bit-identical;
- three deliberate faults each turn the gate red: an unpermuted bias, an unpermuted gain, and a GGUF
  import that skips the permutation;
- a missing shard, a tensor in two shards, and an index naming a file outside its own folder are each
  refused, with fuzz rounds for the index in the same cut.

## After that

### Skip the logits nobody reads when feeding a prompt

`anuk_greedy` (`src/text.cyr`) feeds a prompt one token at a time through `ru_model_fwd_row_s`. Each step
computes logits over the whole vocabulary, and only the last step's are used. At GPT-2-small's sizes the
head is 54 to 56 % of the time (2026-12-22, busy machine). A prototype of the step below took a
128-token prompt from 8.35 to 4.41 s with the same bits (2026-12-22, quiet machine).

- **Needs:** rupantara's decode step without logits, the first item on its roadmap.
- **Change:** call it for every prompt token but the last.
- **Done when** `make text-gate` and `make llama-text` still match id for id, and a long prompt's time in
  `docs/benchmarks.md` is about half.

### Measure quantization against text with a known right answer

**Open question.** 1.10.0 compares a quantized model with the original over 80 GPT-2 and 120 SmolLM2
positions, all from the model's own greedy text. That can say "different" and never "worse". Two 2026
papers agree that the divergence between the two models tracks strong quantization, and one finds that it
stops predicting quality near the original: over 28 and 41 files the rank correlation with the benchmark
score is −0.72 and −0.86, but 0.00 and −0.24 among the files close to the original. So the question is
whether a small top-2 margin predicts a **wrong** answer, not just a changed one.

**Approach.** Score real text, where the next token is known. Report per file:

- loss in nats per token, original and quantized; mean KL; top-1 agreement; the change in the true
  token's probability (the measures llama.cpp's tool reports);
- by margin bucket: how often the original is wrong, how often the quantized model is wrong, and how
  often a changed token fixes or breaks an answer, with the original's own accuracy beside them;
- the spread of each number, by resampling whole passages, because neighbouring tokens are not
  independent.

Use public-domain books, with title and source noted. Don't use WikiText: its text is CC BY-SA, and the
ids would go into a GPL repo.

**First step.** In `src/oracle.cyr`, a sibling of `anuk_text_drift` that scores the given next token,
without the check that the reference reproduces the fixture and without the free-running part. No new
fixture format is needed. A line of `tests/fixtures/*_text_v1.tsv` has four tab-separated fields, and
`anuk_text_fixture` (`src/text.cyr`) reads only the third, `<ids> | <ids>`. So a passage of 128 ids is its
first id, then the other 127. Twenty passages give 2,540 positions. Run the original once per passage and
score all four files against it: five passes instead of eight, about three minutes each at 13.8 tokens
per second (computed).

**Done when:**

- each model has at least 2,000 scored positions for Q8_0, Q4_K_M, Q4_0 and Q2_K, with spreads;
- the original against itself gives KL 0 and no changed token;
- Q2_K is worse than Q8_0 on loss by more than the spread;
- `docs/benchmarks.md` answers the margin question with yes or no. "No" is an acceptable result.

**Tried:** 1.10.0's mean KL on GPT-2 was 2.148 nats for Q4_0 and 0.079 for Q4_K_M.

**Sources:** [arXiv 2606.19558](https://arxiv.org/abs/2606.19558) (the correlations),
[2609.07664](https://arxiv.org/abs/2609.07664), [2407.09141](https://arxiv.org/pdf/2407.09141) (accuracy
can hold while single answers flip), and
[llama.cpp's tool](https://raw.githubusercontent.com/ggml-org/llama.cpp/master/tools/perplexity/README.md).

### Store big converted models as a signed shard set

**Wrong today.** Every load checks an Ed25519 signature over the whole file. For the converted TinyLlama
(4.4 GB) that is 44.6 s of an 86 s `llama-load`. SHA-256 of the same bytes takes 3.6 s on one thread
(2026-12-22, busy machine). A tula shard set signs a small manifest that holds each file's SHA-256, so
the signature is still checked and the trust model stays as it is.

**Approach.** Start with a set of one shard, which needs no new tula code: write the file unsigned, write
a signed manifest beside it with `tula_builder_set_shards`, and load through `tula_set_open`. Use tula's
sharded writer when it exists, so that threads help too. The single signed file stays the default, and
old files keep loading.

**First step.** `--set` on `convert` (`_cv_finish_l` in `src/convert.cyr` makes the signed write), and
let `anuk_llama_tula_import` accept a manifest. The check in `_nfs_check` (`src/nf4_store.cyr`) then moves
to the set.

**Settle first:**

- **Where the metadata lives.** A manifest carries the signature and not the shard's metadata. Repeat
  `anukulana.kind` and `anukulana.layout` in the manifest, or read them from the shard after its digest
  has passed.
- **ifran.** Its store runs `tula_verify` on the one file it is given, so it would mark a manifest
  `verified` with no shard hashed or copied. ifran must open sets, or refuse a manifest, before this
  becomes the form people store. The item is on ifran's roadmap.

**Done when** `llama-load` of the TinyLlama set gives the same parameters bit for bit, its check takes
under 6 s, a changed byte, a swapped shard and a wrong key are each refused, and old single files still
load.

### Read the I2_S ternary tensor type in GGUF

**Wrong today.** Microsoft publishes its ternary embedding models only as GGUF files with I2_S tensors,
with no safetensors file and no `config.json`. `gg_open` refuses the type. The file to use is
[bitnet-embedding-0.6b](https://huggingface.co/microsoft/bitnet-embedding-0.6b) (MIT, 427,935,008 bytes).
Its 270M sibling is built on Gemma 3, whose terms bind what is derived from it, so prefer the 0.6B.

**The layout,** from Microsoft's
[guide](https://raw.githubusercontent.com/microsoft/BitNet/main/docs/bitnet-embeddings-i2s-guide.md) and
the converter it names, and checked on one real tensor on 2026-12-22:

- the type id is 36; the tensor takes `n/4 + 32` bytes;
- each 32-byte block holds 128 values; byte `g` holds values `g`, `g+32`, `g+64` and `g+96`, the first in
  its top two bits;
- code 0, 1, 2 is −1, 0, +1; a value is `(code − 1) × scale`. The converter never writes code 3;
- the scale is an F32 in the first 4 bytes of the 32-byte tail;
- `blk.0.ffn_down.weight` (3072 × 1024) is 786,464 bytes and holds 1,024,515 / 1,093,919 / 1,027,294 of
  codes 0 / 1 / 2, no code 3, and scale 0.0232489.

**Trap.** Microsoft's own C++ quantizer writes other arrangements under the same type id: 64-value blocks
on ARM, and groups of four rows in one x86 build. Nothing in the file says which. Upstream ggml does not
define the type at all: id 36 belonged to one it has removed. So support the converter's layout only, and
say so in `docs/api.md`.

**First step.** The type in `src/gguf.cyr`: refuse `n % 128 != 0`, compute `n/4 + 32` wrap-safe, refuse
code 3, and widen to f64. Fuzz rounds in the same cut.

**Done when** every widened value of a real tensor equals an independent decode, bit for bit, and a short
tensor, a bad size and a code 3 are each refused. Keeping it packed in `convert` (tula's `TULA_DT_TERNARY`
and a `.scale`) is a later step: tula packs four values per byte in another order, so the codes are laid
out again.

**Who uses it.** tentib is the intended first user: one real projection through its ternary product.
Reading the type does not run the model. Running it also needs rupantara's head dimension, a norm before
each projection (seven `*_norm_in` tensors per layer), int8 activations scaled per token, and Qwen's
tokenizer in akshara.

## Waiting

- **Models with a head dimension of their own:**
  [MiniCPM5-1B](https://huggingface.co/openbmb/MiniCPM5-1B/resolve/main/config.json),
  [Qwen3-0.6B](https://huggingface.co/Qwen/Qwen3-0.6B/resolve/main/config.json) and
  [Qwen3-Embedding-0.6B](https://huggingface.co/Qwen/Qwen3-Embedding-0.6B/resolve/main/config.json).
  `anuk_llama_cfg` and the GGUF config function refuse them. Waits for rupantara's head dimension (on its
  roadmap); the two Qwen models also need the Qwen item above.
  - **Can start now:** the float64 fixture for MiniCPM5-1B (revision `ac83f813ba7d`). It is rupantara's
    outside check for that work. First make `load_f64` in `tests/oracle/gen_llama_fixture.py` take
    `head_dim` from the config: its rotary table uses width over heads, which is 96 here and not 128.
  - **When it lands,** pass the heads' total width, and not the model width, to `ru_attn_arena_size` in
    `anuk_frozen_features` (`src/lora_demo.cyr`), and take `head_dim` out of the refusals.
  - **Qwen3-Embedding-0.6B's tensor names have no `model.` prefix** (`layers.0.…`, `norm.weight`), its
    vocabulary is 151,669 and it stores no head.
  - **The embedding model** needs one new entry: the last position's final-norm vector, scaled to length
    1 and cut to 32 to 1,024 values. `anuk_frozen_features` (`src/lora_demo.cyr`) already returns the
    final norm's output, so take its last row. No rupantara change is needed.
  - **Its possible consumer is mneme,** and nobody has asked yet. mneme's roadmap lists it as one of three
    choices for the maintainer, and notes that 28 layers in f64 are slow for indexing many notes. The
    other two are small BERT models, which need a WordPiece tokenizer and an encoder forward that nothing
    here has.
  - **Done when** the fixtures pass, and ten sentences give the reference's vectors and the same
    similarity order.
- **Text in and out for MiniCPM5 and Qwen.** Waits for two new pre-tokenizer profiles in akshara, whose
  roadmap has the splitting rules of both. akshara in turn waits for one of these models to import here.
  Then file the ask in its `docs/development/issues/`; don't build a tokenizer in this repo. Both models
  use byte-level merges that fit akshara's caps. Two things to know on this side: MiniCPM5 puts `<s>`
  before the text and Qwen puts nothing, and both have tokens outside the main vocabulary (510 and 26).
  Done when the ids match the reference tokenizer on a text with digits, accents and mixed scripts, and
  greedy text matches id for id
  ([MiniCPM5's tokenizer](https://huggingface.co/openbmb/MiniCPM5-1B/resolve/main/tokenizer.json),
  [Qwen3's](https://huggingface.co/Qwen/Qwen3-0.6B/resolve/main/tokenizer.json)).
- **Text for TinyLlama.** It runs on ids only: `llama-text` refuses its tokenizer, which has a normalizer.
  akshara's roadmap describes what the Llama-2 family needs and waits for a request from here. Waits for
  someone who wants text from that model; none has asked.
- **LoRA inside the last block's feed-forward layer.** Waits for the maintainer's yes, because it touches
  the standing decision of 2026-07-04. Today's adapter sits on the output head only. The last block's
  feed-forward layer can be trained with no attention backward pass, because nothing below it trains, and
  on Llama-3.1-8B feed-forward-only LoRA beat attention-only LoRA at equal size
  ([source](https://thinkingmachines.ai/blog/lora/)); a study of two hybrid models found the opposite
  there ([source](https://arxiv.org/abs/2604.22127)).
  - **Approach:** freeze everything except low-rank pairs on the block's three feed-forward matrices.
    Port attn11's `swiglu_bwd` and `rms_bwd` (`attn11/src/ops.cyr`), which finite differences already
    check; don't derive them again.
  - **The layer's input:** after `ru_block_fwd`, its buffer `b` holds the normed input and `attn_out` the
    attention result. The model entries overwrite the caches, so run `ru_swiglu_fwd` directly.
  - **Done when** finite differences agree for every adapter matrix, zeroed adapters are bit-identical to
    the base, and held-out loss falls below the head-only adapter's over three seeds at about equal size
    (on SmolLM2-135M: head rank 1 is 49,728 values, the three pairs at rank 8 are 50,688). If it doesn't,
    record that and stop.
- **Per-layer LoRA adapters.** Waits for attn11's backward chain (see Standing decisions).
- **The head-adapter training step** (about 17.5 ms; T=8, C=768, V=50257, r=8). anukulana's own two loops
  are packed, bit-identical. The rest is rosnet's and rupantara's: the matrix products, and
  `ru_softmax_fwd` over the 402k logits, the largest piece at about 6.7 ms, two thirds of it the cyrius
  `f64_exp` builtin (x87 on x86_64). Waits for a parity decision between rupantara and attn11, because a
  faster `exp` changes bits.
- **A packed quantized forward** (dequantize inside the matmul). Waits for quantized linears in rosnet;
  until then quantized weights widen at load. rosnet needs to know which format comes first: `convert`
  keeps Q8_0, Q4_0 and Q4_1 packed today, and Q8_0 has the simplest codes.
- **A digest-pinned load for converted files.** Superseded by the shard set above; the maintainer should
  confirm before it is dropped. The idea was `gpt2-load --sha256 <hex>`: accept the file on a SHA-256 the
  caller pins, instead of verifying the signature on every run. That changes the trust model, and the
  shard set reaches the same speed without doing so.
- **Pin CI's cyrius installer to the release** instead of `main`. Waits for an ecosystem-wide decision by
  the maintainer.
- **Schedule `realweights.yml`.** It is manual today, because each uncached run fetches the 548 MB
  checkpoint. Waits for the maintainer; the workflow's header shows the trigger to add.

**For the maintainer to decide:** the last-block adapter, dropping the digest-pinned load, the CI
installer, and the `realweights.yml` schedule.

## Looked at and not worth it

- **IQ1, IQ2 and IQ3 GGUF types.** Their grids exist only as tables inside ggml, with no specification.
- **MXFP4, NVFP4 and FP8 in GGUF.** They ship mostly with mixture-of-experts models too large for an f64
  forward.
- **The 1-bit Q1_0 type, for now.** Bonsai-1.7B uses it and is Apache-2.0. It first needs the Qwen3
  mapping above and YaRN position scaling in rupantara, and no one has asked for the model.
- **Hybrid models** (Qwen3.5, Gemma 4, LFM2, Falcon-H1). They mix in recurrent, convolution or
  sliding-window layers, which rupantara does not have. LFM2 and Falcon-H1 also carry their own licences.
- **Granite 4.0 nano.** It adds four multipliers to the llama block, for one model family.
- **Llama 3.2.** It needs a second position-scaling rule, and Meta's community licence covers it.
- **A larger caller-owned config.** rupantara's descriptor grew compatibly (its ADR 0005): the 8-slot
  `cfg` is unchanged, and a llama `cfg` uses the opt-in extended form.
- **Faster big-file signing.** Done in sigil 3.14.0: `convert` went from 78.1 s to 20.5 s and `gpt2-load`
  from 26.2 s to 8.1 s in 1.8.3. For multi-gigabyte files the shard set is the next step.

## 2.0.0 — backlog (only what 1.x can't carry)

A 2.0 breaks the frozen surface (`docs/api.md`, `STABILITY.md`), so it collects only changes with no
additive path. Nothing here is scheduled.

- **Source-precision (or f32) packed params.** Every import entry returns an f64 buffer by contract:
  1 GB at 124M params, 8.8 GB at 1.1B, 20.1 GB at 2.5B. Needs f32 paths in rosnet and rupantara first.
- **Removing the GPT-2-named functions and commands,** once the architecture-neutral ones (see the Qwen
  item) have been there for a while.
- **Checkpoint layout v2:** the config and provenance in tula metadata only, retiring the frozen
  `"cfg"` F64 tensor, and an adapter layout for per-layer adapters if the 1.x names can't extend
  additively.

---

## Gates / relations

- **Dependencies** (all released; tags in `cyrius.cyml`): tula · rupantara · rosnet · sigil ·
  akshara (its GPT-2 profile, for `gpt2-text` and `llama-text`) · stdlib bayan / math / ganita / unicode.
- **Upstream gates on this plan:**
  - rupantara: a decode step without logits, and a head dimension of its own;
  - tula: a sharded writer (only for sets of more than one shard);
  - ifran: shard manifests opened or refused, before sets become the normal form;
  - akshara: the MiniCPM5 and Qwen pre-tokenizer profiles;
  - rosnet: quantized linears, and an f32 path.

  Larger models will want rosnet's mabda GPU profile (deferred).
- **Cross-repo asks:** every request filed on 2026-11-09, in either direction, is resolved (`state.md`).
- **Boundary:** training/backward → attn11 · QAT → tentib · the format → tula · the forward →
  rupantara · sampling beyond greedy → the Type-2 reference. Rotation-PTQ and one-shot sparsity stay
  research-watch.
- **Ecosystem:** gap #1's importer — the AGNOS planning docs `type3-weight-import.md` +
  `software-port-path.md`.

## Small corrections to make

- `CHANGELOG.md`, header: "pre-1.0 — surface still moving, no API freeze until v1.0". The API froze at
  1.0.0.
- `src/convert.cyr`, header comment: "about 18 MB/s today" and "the speed is sigil's to cut (roadmap,
  1.x.x)". sigil 3.14.0 raised it: tula's `make bigfile-signed` verifies 2.36 GB at about 122 MB/s
  (2026-12-22, quiet machine). The "~27 s to verify" and "~54 s to sign" beside it are old too.
- `docs/benchmarks.md`: "The roadmap tracks it (1.x.x)" now means "The head-adapter training step" under
  "Waiting".
