# anukulana — Public API (1.x FROZEN)

> **Frozen at v1.0.0 (2026-07-04).** anukulana is a **reference binary** (like
> attn11 / tarka / prajna) — the primary public surface is the **CLI**; the
> module functions below are frozen for in-repo/test consumption and for any
> future consumer that links the sources. Additions land as 1.x minors
> (additive only). Symbols prefixed `_` are internal and out-of-freeze. See
> [`STABILITY.md`](../STABILITY.md).

## The CLI (the primary surface)

| Command | Contract |
|---|---|
| `inspect <file.tula> [--pk <key file>]` | open a sovereign tula checkpoint: list tensors + report signature status. *(1.4.0)* Prints the file's signed metadata, reads files of any size, and with `--pk` (a 32-byte public key, or a 64-byte seed\|\|pk whose halves agree) verifies the signature: exit 1 for a bad signature **or an unsigned file** |
| `version` | print the packed version int (`major*10000 + minor*100 + patch`) |
| `gpt2 <model.safetensors>` | import a real GPT-2-small checkpoint, run its forward, cross-check batch == KV-cache decode (bit-identical); the no-oracle validation |
| `gpt2-oracle <model.safetensors> <fixture.bin>` | the **HF-fidelity gate**: per-position argmax must equal HF's exactly, last-row maxrel ≤ 1e-5 vs the committed reference fixture |
| `gpt2-lora <model.safetensors>` | LoRA head-adapter fine-tune over the frozen base (Adam); gates adaptation 8/8 + base bit-frozen + adapter-off bit-identical |
| `gpt2-qlora <model.safetensors>` | QLoRA: NF4-quantize the whole base (tula codec + local double-quant), adapter recovers the task over the frozen 4-bit base |
| `gpt2-tula <model> <ckpt.tula> <adapter.tula> [--sk <operator.sk>]` | signed persistence round-trip: save/load NF4 checkpoint + adapter, everything bit-identical, tamper/wrong-key rejected. `--sk` *(1.1.1)*: sign with a real 64 B seed\|\|pk operator key file (ifran's `keys init` layout) instead of the ephemeral demo key — a control plane's `store add` then records `verified` |
| `gpt2-gguf <model.gguf>` *(1.1.0)* | import via the **GGUF door** (llama.cpp format), run the forward, cross-check batch == KV-cache decode (bit-identical) |
| `convert <model.{safetensors,gguf}> <out.tula> [--sk <operator.sk>]` *(1.5.0)* | write the model as a **signed tula file at its source precision** (F64/F32/F16/BF16, HF GPT-2 names and shapes; GGUF weights transposed back), with metadata and provenance, then reload it and require its packed params **bit-identical** to a direct import. Without `--sk` it signs with the demo key (integrity only). Safetensors heads come from `config.json`'s `n_head` beside the model, else 12 |
| `gpt2-load <model.tula> [--pk <key file>]` *(1.5.0)* | import a converted file (signature verified; without `--pk`, against the demo key) and run the batch == KV-cache decode check |
| `gpt2-text <model.{safetensors,gguf}> <prompt> [--n <count>] [--vocab <dir>] [--ids]` *(1.6.2)* | **text in, text out**: load GPT-2's tokenizer from HF's `vocab.json` + `merges.txt` (in `--vocab <dir>`, else beside the model) through akshara's GPT-2 profile, require its known ids (`Hello` 15496, ` world` 995, `,` 11, ` the` 262, `<\|endoftext\|>` 50256), import the model (GGUF by magic, else safetensors), and continue the prompt greedily through the KV-cache decode for up to `--n` tokens (default 20, at most 1,024), stopping at `<\|endoftext\|>` or a full context. The text goes to stdout as it is generated; the counts and ms per token to stderr; `--ids` adds `ids: <prompt ids> \| <generated ids>` to stderr. Greedy only. `make text-gate` requires HF transformers' greedy continuations of `tests/fixtures/gpt2_text_v1.tsv`'s prompts, id for id |
| `gpt2-cross <model.safetensors> <model.gguf>` *(1.1.0)* | the **cross-format gate**: the same checkpoint through both foreign parsers must produce bit-identical packed params AND logits |
| `llama <model.safetensors>` *(1.8.0)* | import a **llama-architecture** checkpoint (`LlamaForCausalLM`: RMSNorm, RoPE, SwiGLU, GQA, tied or untied head) from HF safetensors, its config from the `config.json` beside it, onto rupantara's extended descriptor; print the config, run the forward and cross-check batch == KV-cache decode (bit-identical) |
| `llama-gguf <model.gguf>` *(1.8.0)* | the llama import through the **GGUF door** (config from the `llama.*` metadata; no RoPE permutation, since llama.cpp's converter already undid HF's), run the forward, cross-check batch == KV-cache decode (bit-identical) |
| `llama-cross <model.safetensors> <model.gguf>` *(1.8.0)* | the llama **cross-format gate**: both doors must give the same descriptor (all 24 slots), bit-identical packed params and logits. With a GGUF from llama.cpp's converter (`tests/oracle/gen_llama_gguf.sh`) it holds anukulana's HF RoPE permutation to llama.cpp's |
| `llama-load <model.tula> [--pk <key file>]` *(1.8.1)* | run a **converted llama file** (`convert` of a llama source, layout `hf-llama`): signature verified (the demo key without `--pk`), packed through the safetensors door's mapping, batch == KV-cache decode checked. `convert` takes the llama path for a GGUF of architecture `llama` or a safetensors whose `config.json` says `model_type` `llama`, and requires its reload bit-identical to the direct import (all 24 descriptor slots, every param) |
| `llama-lora <model.{safetensors,gguf}>` *(1.8.1)* | `gpt2-lora` for llama (either door, by magic; context 8): the head adapter over the frozen import, on the tied or untied head. First gate: the frozen features × head equal rupantara's `ru_model_fwd_n` logits bit for bit; then gpt2-lora's (no-op start, loss descends, 8/8, base checksum unchanged) |
| `llama-qlora <model.{safetensors,gguf}>` *(1.8.1)* | `gpt2-qlora` for llama: the whole packed base NF4-quantized (tula's codec + double-quantized scales), the same head adapter over the 4-bit base; the same first gate on the f64 base, then gpt2-qlora's (NaN-free, loss descends, 8/8, NF4 codes unchanged) |
| `llama-qgguf <reference> <quantized.gguf> [--fixture <fixture.bin>] [--text <fixture.tsv>]` *(1.8.1)* | a **llama.cpp-quantized llama** against the unquantized import of the same checkpoint (HF safetensors with its `config.json`, or an F32 / F16 GGUF): `gpt2-qgguf`'s gates and report for llama (same 24-slot descriptor, a block-typed tensor, NaN-free, batch == decode bit-identical, relative RMS weight error < 1). With ggml's own F32 dequantization as the reference (`tests/oracle/gen_llama_quants.sh --oracle`) the params differing are 0; `make llama-qgguf` requires that for all ten types. *(1.10.0)* `--text` as for `gpt2-qgguf` (`tests/fixtures/llama_text_v1.tsv`) |
| `llama-text <model.{safetensors,gguf}> <prompt> [--n <count>] [--vocab <dir>] [--ids]` *(1.8.2)* | **text in, text out for llama**, through SmolLM2's tokenizer: `tokenizer.json` (in `--vocab <dir>`, else beside the model) installed by `anuk_tok_json_load`, which takes only a byte-level BPE with SmolLM2's digit-splitting pre-tokenizer and refuses anything else, naming what differs; the model imported through either door at its own context; then `gpt2-text`'s greedy generation and output, `--ids` included. `make llama-text` requires HF transformers' greedy continuations of `tests/fixtures/llama_text_v1.tsv`'s prompts, id for id, through both doors |
| `llama-oracle <model.safetensors> <fixture.bin> [--f64]` *(1.8.0)* | the llama **HF-fidelity gate**: per-position argmax equal to HF's exactly, and the last row's maxrel ≤ 1e-4 against a fixture of HF in float32 (`tests/fixtures/llama_oracle_v1.bin`), or ≤ 1e-11 with `--f64` against HF in float64 throughout (`tests/fixtures/llama_oracle_f64_v1.bin`). `make llama-fidelity` runs both and `llama` on SmolLM2-135M |
| `gpt2-qgguf <reference> <quantized.gguf> [--fixture <fixture.bin>] [--text <fixture.tsv>]` *(1.6.0)* | a **llama.cpp-quantized GPT-2** (Q4_0 / Q4_1 / Q5_0 / Q5_1 / Q8_0; *(1.6.1)* the K-quants, e.g. `Q4_K_M`) against the unquantized import of the same checkpoint (HF safetensors, heads from a `config.json` beside it, or an F32 / F16 GGUF). Gates: same config, at least one block-typed tensor, NaN-free, batch == decode bit-identical, weights closer to the reference than zero is (relative RMS error < 1). Reported: the tensor types, the params that differ bit for bit *(1.6.1)*, the weight error (max, relative RMS), the logit drift and the argmax agreement over 8 positions. *(1.6.1)* `--fixture <fixture.bin>` adds the agreement with HF's argmax over the HF-oracle fixture's positions (48 for `tests/fixtures/gpt2_oracle_v1.bin`), for the file and for the reference. *(1.10.0)* `--text <fixture.tsv>` adds the **drift on text** over a text fixture's prompts (`tests/fixtures/gpt2_text_v1.tsv`), whose continuations the reference must reproduce (else refused): at each continuation position, top-1 agreement and KL(reference ‖ quantized) in nats (mean and max); the agreement bucketed by the reference's own top-2 margin (< 0.5, 0.5 to 2, ≥ 2); and the quantized model's own greedy continuations against the fixture's (tokens before the first divergence, prompts matched in full). Reported, not gated |

Exit code 0 = all gates PASS; 1 = a gate failed or an argument is missing (each
command prints which); 2 = an unknown command or option *(1.2.2; an unknown
command used to print the usage and exit 0)*. Results go to stdout, errors to
stderr *(1.2.2)*. `help` / `--help` / `-h` print the usage. `make fidelity` wraps
`gpt2-oracle` with the committed fixture; *(1.8.0)* `make llama-fidelity` runs both llama
gates and `llama`.

## Module surface (frozen)

### Foreign import — `src/safetensors.cyr` (untrusted input)
`st_open(buf, len)` → reader | 0 (**the untrusted-input gate** — bounds-checked
header/offsets, malformed → clean reject; *(1.2.2)* integer non-negative dims
whose product can't wrap, and a fixed-width tensor's payload exactly shape ×
element size; fuzz-gated in `tests/tcyr/fuzz.tcyr`) · `st_read_file(path,
maxlen)` · `st_open_mmap(path)` (zero-copy, for >256 MB files) · accessors
`st_count` / `st_entry` / `st_entry_{name,name_len,dtype,ndim,dim,nelems,data}` /
`st_find` (`st_entry_dim` is 0 past ndim, 1.2.2) · `st_read_f64(r, e, dst)`
(widens F64/F32/F16/BF16 per dtype). *(1.3.0)* `st_read_f64_range(r, e, start, n,
dst)` → 0 | -1 (a flat element range, widened; -1 outside the tensor or for a
dtype that isn't a float weight) · `st_entry_nbytes(e)` (the payload's byte
span) · `ST_MAX_ELEMS()` (2^56, the element-count cap).

### GPT-2 mapping — `src/gpt2.cyr`
`anuk_gpt2_import(path, nh, T_run, cfg)` → params | 0 — one-shot: mmap → infer
config (heads passed in; NOT in safetensors) → pack onto rupantara's layout
(fused-QKV column split, **no transpose**). `anuk_gpt2_infer_cfg` /
`anuk_gpt2_pack` are the two halves. *(1.2.1)* The inferred config, and again the
config with `T_run` applied, must pass rupantara's `ru_cfg_check`, or import
returns 0 and `anuk_gpt2_infer_cfg` returns -1. *(1.5.1)* `T_run = 0` keeps the
file's own context (`wpe`'s rows, 1024 for GPT-2): one import then serves every run
length through rupantara's `ru_model_fwd_n(_s)` (rupantara 0.6), so nothing is
repacked per length, and its rows are bit-identical to a `T_run = n` import's
`ru_model_fwd`. *(1.2.2)* Every tensor must have
exactly HF GPT-2's shape (`wte` [V,C], `wpe` [≥T,C], `c_attn.weight` [C,3C], …),
not just its element count; `anuk_gpt2_pack` returns -2 otherwise. *(1.10.3)*
`anuk_gpt2_infer_cfg` returns -1 for a file that lacks a block's `ln_1.weight`, the
tensor it counts blocks by. The other doors refuse a file holding more blocks than it
declares: `anuk_ggpt2_infer_cfg` and `anuk_llama_gg_cfg` by `block_count`,
`anuk_llama_import` by `num_hidden_layers`, the converted-file loaders by `cfg`.
`anuk_gpt2_import` also returns 0 when the `config.json` beside the file gives another
`n_layer`.
*(1.3.0)* `anuk_decode_check(cfg, params, tokens, Lb)` → the number of differing
logits | a negative `RU_ERR_*` — the batch forward over `T` tokens into `Lb`
(`T`×`V`), then the KV-cache decode token by token, compared bit for bit;
allocation-free per token (the `gpt2` / `gpt2-gguf` gate) · *(1.5.1)*
`anuk_decode_check_n(cfg, params, tokens, n, Lb)` — the same over the first `n`
positions (`1 <= n <= T`; `Lb` is `n`×`V`), so a full-context import checks a short
run: the batch is `ru_model_fwd_n_s`; `RU_ERR_POS` for `n > T`, `RU_ERR_ARG` for
`n < 1`. `anuk_decode_check` is its `n = T` case ·
`anuk_argmax_matches(logits, targets, T, V)` → how many of the `T` rows have
their argmax at `targets[t]`.

### Foreign import — `src/gguf.cyr` (untrusted input; added 1.1.0)
`gg_open(buf, len)` → reader | 0 (GGUF v2/v3 — typed-KV walk with structural
skip of unread values, ne-order tensor infos, `general.alignment`, per-tensor
extent validation; wrap-safe bounds throughout; fuzz-gated in
`tests/tcyr/fuzz.tcyr`) · `gg_open_mmap(path)` · accessors `gg_count` /
`gg_entry` / `gg_entry_{name,name_len,ndim,dim,gtype,nelems,data}` / `gg_find`
· KV lookups `gg_kv_int(r, key, found)` / `gg_kv_str(r, key, out_len)` ·
`gg_read_f64(r, e, dst)` (widens F32/F16; see 1.6.0 for the block types).
*(1.2.2)* Element counts are checked at every multiply; KV integers are read at
their own width and i8/i16/i32 sign-extended; `gg_entry_dim` is 0 past ndim.
*(1.10.3)* Two tensors, or two metadata keys, of one name are refused, and so is an array
of arrays, as ggml refuses them.
*(1.3.0)* `gg_read_f64_range(r, e, start, n, dst)` → n | -1 (a flat element
range, widened) · `GG_MAX_ELEMS()` (2^29, the element-count cap).
*(1.6.0)* **llama.cpp's legacy block types** open and read: Q4_0, Q4_1, Q5_0, Q5_1
and Q8_0 (32 weights per block; ids `GG_T_Q4_0()` 2, `GG_T_Q4_1()` 3,
`GG_T_Q5_0()` 6, `GG_T_Q5_1()` 7, `GG_T_Q8_0()` 8, with `GG_T_F32()` 0 and
`GG_T_F16()` 1). `gg_read_f64` / `gg_read_f64_range` give **exactly ggml's own f32
dequantization**, widened (any range, on or off block boundaries). `gg_open` also
requires a block tensor's `ne0` to be whole blocks, and still rejects every other
type id (the K-quants among them). `gg_entry_nbytes(e)` (the payload's bytes) ·
`gg_type_name(t)` (`"Q8_0"`, …, `"?"`) · `gg_type_is_quant(t)`. Held by
`tests/fixtures/gguf_qblocks_v1.gguf` (gguf-py's `dequantize` as the oracle) and
fuzz rounds against a guard page.
*(1.6.1)* **The K-quants** open and read the same way: Q2_K, Q3_K, Q4_K, Q5_K and
Q6_K (256-weight superblocks; ids `GG_T_Q2_K()` 10 … `GG_T_Q6_K()` 14), so
llama.cpp's standard mixes (`Q2_K`, `Q3_K_M`, `Q4_K_M`, `Q5_K_M`, `Q6_K`) import. A
K-quant tensor's `ne0` must be whole superblocks. Still rejected: Q8_K (15, not a
storage type), the IQ / TQ types, MXFP4 and BF16. Held by
`tests/fixtures/gguf_kblocks_v1.gguf` (gguf-py's `dequantize`) and, on real files,
by llama.cpp's own dequantization (`tests/oracle/gen_kquants.sh --oracle`).

### GPT-2 mapping (GGUF) — `src/gpt2_gguf.cyr` (added 1.1.0)
`anuk_ggpt2_import(path, T_run, cfg)` → params | 0 — one-shot: mmap → infer
config **from KV metadata** (`general.architecture` must be `gpt2`; heads come
from `gpt2.attention.head_count` — unlike safetensors, GGUF carries them) →
pack onto rupantara's layout (ggml `[out, in]` **transposed back** to
`[in, out]`, fused-`attn_qkv` split by out-range). `anuk_ggpt2_infer_cfg` /
`anuk_ggpt2_pack` are the two halves. *(1.2.1)* `anuk_ggpt2_infer_cfg` returns -1
for a config `ru_cfg_check` rejects (e.g. `head_count = 0`, or one not dividing
`embedding_length`). *(1.2.2)* Every tensor must have exactly its expected
`ne` (an `attn_qkv` with more or fewer than 3C output rows is rejected).
*(1.5.1)* `T_run = 0` keeps the file's own context (`position_embd`'s rows), as for
the safetensors door; `anuk_ggpt2_infer_cfg` reads it the same way. *(1.6.0)* Any
tensor may be in a block type (llama.cpp quantizes `token_embd` and the four block
weights); the import holds ggml's dequantized values as f64.
`anuk_weight_drift(p, q, n, out)` (in `src/gpt2.cyr`) → 0 — `out[0]` the max
`|p - q|`, `out[1]` the relative RMS error `sqrt(Σ(p-q)² / Σp²)` (both f64),
`out[2]` the NaN count in `q`, which both sums skip; `gpt2-qgguf`'s measure.

### Fidelity — `src/oracle.cyr`
`anuk_gpt2_oracle(model_path, fix_path)` → 0 | 1. Fixture format v1 documented
at the module head; gate = exact argmax every position + last-row maxrel ≤
`ORACLE_GATE_MAXREL()` (1e-5) + NaN-free. *(1.8.0)* `ORACLE_GATE_MAXREL_LLAMA()` (1e-4)
and `ORACLE_GATE_MAXREL_F64()` (1e-11) are the llama gates (`src/llama.cyr`); the
scoring is shared, and `gpt2-oracle`'s output is unchanged. *(1.6.1)*
`anuk_oracle_agreement(fix_path, cfg, params, out)` → the positions whose argmax
equals HF's | -1 — any imported model over the fixture's sequences; `out[0]` the
positions compared, `out[1]` the worst last-row max |logit − HF's| (f64). Reported,
not gated (`gpt2-qgguf --fixture`).
*(1.10.0)* `anuk_text_drift(cfgR, pR, cfgQ, pQ, recs, n, out)` → 0 | -1 (the reference
does not reproduce a continuation) | -2 (a sequence past either context or vocabulary, or the
vocabularies differ) | -3 (a refused forward or decode, or no memory): the drift on text over
`anuk_text_fixture`'s records. `out` (12 cells): positions; agreements; KL sum and max (f64);
(positions, agreements) for reference margins < 0.5, 0.5 to 2, ≥ 2; free-running tokens matched
before each prompt's first divergence; prompts matched in full. Both models run each sequence in
one batch forward; the KL's softmaxes are in f64.
*(1.10.0)* `anuk_text_fixture(path, out, cap)` → sequences | -1 (unreadable) | -2 (a malformed
line) | -3 (more than `cap`) (`src/text.cyr`): a text fixture's `prompt ids | continuation ids`
fields as 24-byte records (ids, prompt length, continuation length); `#` lines and empty lines
skipped.

### LoRA — `src/lora.cyr`
`lora_init(A, B, K, r, N, std)` (A gaussian via tyche, B zero) ·
`lora_fwd(x, A, B, u, t, y, M, K, r, N, s)` (`y += s·(x·A)·B`, caches u) ·
`lora_bwd(x, u, A, B, dy, dA, dB, dys, du, dxs, M, K, r, N, s)` (**two rosnet
`linear_bwd` passes** — dA/dB accumulate; FD-gated entry-by-entry) ·
`lora_merge(W, A, B, tmp, K, r, N, s)` (untied matrices only) ·
`lora_xent_loss(logits, probs, targets, M, V)` / `lora_xent_bwd(...)` ·
`lora_sgd(P, dP, n, lr)` · `lora_adam(P, dP, m, v, n, lr, step)` (bias-corrected;
**required on real-GPT-2 features** — flat-lr SGD diverges on the
massive-activation outlier dims).

### NF4 — `src/nf4.cyr` (delegates to tula's codec)
`NF4_BS()` (=`TULA_NF4_BLOCK`=64) · `NF4_SBS()` (=256) · `nf4_value` / `nf4_code`
/ `nf4_quant` / `nf4_dequant` (thin over `tula_nf4_*`) · **local layer:**
`nf4_dq_pack(scales, nblocks, q8, supers)` / `nf4_dq_unpack(...)` —
superblock-256 double-quantization of the per-block scales (symmetric-u8;
error ≤ 1/254 relative per scale).

### Convert — `src/convert.cyr` (added 1.5.0)
`anuk_convert_safetensors(src_path, nh, out_path, sk)` / `anuk_convert_gguf(src_path,
out_path, sk)` → 0 | -1 — write a signed tula file holding HF GPT-2's tensor set
under its HF names and shapes, each in its source dtype (safetensors payloads
copied byte for byte; GGUF's `[out, in]` weights transposed back exactly, so both
doors give byte-identical tensors), the full context, a `"cfg"` F64 [8] tensor and
metadata (`anukulana.kind = model`, `anukulana.layout = hf-gpt2`, `.config`,
`.source.*`, and `hf.config` from a `config.json` beside the source). Same inputs →
byte-identical files. -1 for a source the importer would refuse or a failed write, and
*(1.10.3)* for an `out_path` that is the source file or the `config.json` beside it
(nothing is written), or a safetensors source whose blocks are not the `n_layer` of that
`config.json`.
*(1.6.0)* A block-typed GGUF tensor is written as **F32 holding exactly ggml's
dequantized values** (each is an f32), so the file loads to what importing the
GGUF gives; the source's block types are recorded as `anukulana.source.quant`
(`"Q4_0"`, or a comma-separated list). *(1.6.1)* **Q8_0 is kept packed**, losslessly:
the tensor is written as **INT8 codes** in HF's layout with an **F16 sidecar
`<name>.scale`** holding ggml's block scales as they are, one per 32 codes along one
axis. The sidecar's shape names the axis: `[d0/32, d1]` (blocks down dim 0, a
Conv1D weight transposed back), `[d0, d1/32]` (along dim 1, an embedding) or
`[d0/32]` (a vector); the two 2-D shapes can't coincide. A code `q` with scale `d`
loads as `q × d`, exactly the GGUF import's value, so the reload stays
bit-identical. Packed types are recorded as `anukulana.packed`. *(1.9.0)* **Q4_0 and
Q4_1 are kept packed too**, on tula's INT4 (ADR 0011) and UINT4 (ADR 0015):
- **Q4_0** as **INT4 codes** (`q − 8`) with an F16 `<name>.scale`; a code `c` loads as `c × d`.
- **Q4_1** as **UINT4 codes** (`q`) with an F16 `<name>.scale` (`d`) and an F16
  **`<name>.min`** (`m`) of the same shape; a code loads as `q × d + m` rounded to f32, as ggml
  computes it.

The codes are in HF's element order and tula's layout (element `2k` in byte `k`'s low nibble),
two to a byte, and the sidecars take Q8_0's shapes. The reader refuses a 4-bit tensor without
its F16 sidecars of a valid shape, and a UINT4 whose `.min` lies on a different axis from its
`.scale`. Q5_0 / Q5_1 (no 5-bit dtype in tula) and the K-quants (two-level scales) stay exact
F32.
`anuk_tula_import(path, pk, T_run, cfg)` → params | 0 — open a converted file
(strict validation, Ed25519 under `pk` required, kind/layout checked, `T_run` ≤
the file's context; *(1.5.1)* `T_run = 0` is the file's context; *(1.10.2)* its config
must be GPT-2's: attention biases, and `nkv = nh`) and pack it
through the same mapping as the safetensors door, so it lands bit-identical to the
direct import. `anuk_hf_n_head(text, fallback)`
(`n_head` from a `config.json` text). The pack's tensor source is shared:
`GSRC_ST()` / `GSRC_TULA()` and `anuk_tula_read_f64_range(r, e, start, n, dst)` (in
`src/gpt2.cyr`). Loading verifies the whole file's signature every time: `gpt2-load` of
GPT-2 small (~500 MB) takes about 8 s with sigil 3.14.6's SHA-512 (26 s with 3.13.15).

### Text — `src/text.cyr` (added 1.6.2)
Tokenizing is akshara's: anukulana consumes its pretrained-GPT-2 profile
(`dist/akshara-gpt2.cyr`, akshara 1.3.4; its `gpt2_tok_*` calls).
`anuk_vocab_load(vocab_path, merges_path)` → vocabulary size | -1 (vocab.json unreadable
or over `ANUK_VOCAB_FILE_MAX()`, 64 MiB) | -2 (not a JSON object of string → integer) |
-3 (ids not 0..n-1, each once) | -4 (merges.txt unreadable, or more lines than akshara
takes) | -10 + r (akshara's `gpt2_tok_load` refused with r, so -11..-17). merges.txt's
`#version` first line, empty lines and `\r\n` endings are handled. A refusal leaves the
installed tokenizer as it was.
*(1.8.2)* `anuk_tok_json_load(path)` → vocabulary size | -1 (unreadable, over 64 MiB, or
not a JSON object) | -2 (`model.vocab` not an object of string → integer, or `model.merges` not
a list of `"left right"` strings or `[left, right]` pairs) | -3 (ids not 0..n-1, each once) |
-4 (a normalizer) | -5 (a pre-tokenizer other than `Sequence [Digits {individual_digits: true},
ByteLevel {add_prefix_space: false, use_regex: true}]`) | -6 (a post-processor) | -7 (a model
that is not a plain BPE) | -10 + r (akshara's `gpt2_tok_load_partial` refused with r): HF
tokenizers' `tokenizer.json` in SmolLM2's shape, installed with every id in `model.vocab`; a
byte with no single-byte token is dropped when encoding, as HF drops it. A refusal leaves the
installed tokenizer as it was.
`anuk_text_encode(text, len, out)` → ids written | akshara's encode error | -3 (no
scratch). *(1.8.2)* `anuk_text_encode_digits(text, len, out)`: the same through akshara's
`gpt2_tok_encode_digits`, every numeric character a piece of its own first. `anuk_gpt2_tok_check()` → 0 | -1: the installed tokenizer gives GPT-2's known
ids. `anuk_greedy(cfg, params, ids, n_prompt, n_new, eot, out, emit)` → ids generated |
`RU_ERR_*` — feeds the prompt into the KV cache (*(1.10.4)* computing logits for its last id
alone, `ru_model_fwd_row_kv_s` for the others), then takes the argmax of the last logits up to `n_new` times, stopping after `eot` (-1 for none) or when the next
position would pass the context; `emit = 1` writes each id's bytes to stdout (not `eot`'s).
Equal to recomputing the full forward at every step (`tests/tcyr/text.tcyr`).

### llama — `src/llama.cyr` (added 1.8.0)
The HF safetensors door for `LlamaForCausalLM`. A llama `cfg` is rupantara's extended
descriptor: allocate `anuk_llama_cfg_bytes()` (`ru_cfg_slots()` × 8 = 192 bytes), not 64.
`anuk_llama_cfg(text, cfg, T_run)` → 0 | -1 (with a message on stderr): fills `cfg` from a
`config.json`'s text. Requires `model_type` "llama"; `hidden_act` "silu" when given;
positive integer `vocab_size`, `hidden_size`, `num_attention_heads`, `num_hidden_layers`,
`intermediate_size`, `max_position_embeddings`; `num_key_value_heads` (default: the
heads) dividing the heads; an even head dimension, equal to `head_dim` when that is given.
Maps `rms_norm_eps` to eps = 1/N only when 1/N is exactly the parsed value (default 1e-6,
LlamaConfig's), `rope_theta` as a whole number (an integer or an integral float; default
10000) and `tie_word_embeddings` to the head kind (default untied). Refuses
`attention_bias`, `mlp_bias` and a non-null `rope_scaling`. `T_run > 0` sets the context;
0 keeps `max_position_embeddings`.
`anuk_llama_pack(r, cfg, params)` → 0 | -1 missing | -2 shape | -3 dtype: a safetensors
reader into rupantara's packed layout. Every projection is transposed from HF's
`[out, in]`; Wq and Wk rows are permuted from HF's half-split RoPE form to the interleaved
pairs rupantara rotates (HF row `h·hd + p·hd/2 + i` → column `h·hd + 2i + p`); the bias
and RMSNorm beta slots are written as zeros. `anuk_llama_bad_name()` → the tensor name
behind the last failure, or 0.
`anuk_llama_import(path, T_run, cfg)` → params | 0 (with a message naming the tensor or
field): the config.json beside `path`, then the pack into a fresh mmap'd buffer.
`anuk_llama_describe(cfg)` prints the descriptor's fields.
*The GGUF door:* `anuk_llama_gg_cfg(r, cfg, T_run)` → 0 | -1 (with a message): the
descriptor from a GGUF reader's `llama.*` metadata — `general.architecture` "llama";
`embedding_length`, `block_count`, `feed_forward_length`, `attention.head_count`,
`context_length` required; `attention.head_count_kv` (default: the heads); V from
`token_embd`'s outer dim (`llama.vocab_size` must agree when given); tied when there is no
`output.weight`; `rope.freq_base` a whole number (default 10000);
`attention.layer_norm_rms_epsilon` required, an f32 mapped to 1/N when 1/N rounds to it.
Refuses experts, RoPE scaling (a type other than `none`, or `rope_freqs.weight`), biases,
and a `rope.dimension_count` / key or value length off the head dimension.
`anuk_llama_gg_pack(r, cfg, params)` → as `anuk_llama_pack`, with GGUF names and no RoPE
permutation; any dtype `gg_read_f64_range` reads. `anuk_llama_gg_import(path, T_run, cfg)`
→ params | 0. `anuk_llama_cross(st_path, gg_path)` → 0 | 1: `llama-cross`.
`gg_kv_float(r, key, found)` (`src/gguf.cyr`) → an f32 or f64 KV as f64 bits; `found` gets
32, 64 or 0.
`anuk_llama_oracle(model_path, fix_path, f64)` → 0 | 1: `llama-oracle`.
Proven against SmolLM2-135M and TinyLlama-1.1B (untied head, 1.1 B params): argmax exact
at all 48 fixture positions of each; last-row maxrel 1.69e-5 / 1.93e-5 against HF in float32
and 6.1e-14 / 1.9e-13 against HF in float64 throughout. `make tinyllama-fidelity` runs
TinyLlama's (about 13 GB of memory at peak).

### llama persistence — `src/llama_tula.cyr` (added 1.8.1)
File layout `hf-llama`: HF llama's tensors under HF names and `[out, in]` shapes, Wq / Wk in
HF's half-split row order, at source precision (from GGUF: rows un-permuted, block types as
exact F32, Q8_0 packed as INT8 + F16 `.scale` `[out, in / 32]`, and *(1.9.0)* Q4_0 / Q4_1
as INT4 / UINT4 with the same `.scale` and Q4_1's `.min`); `cfg` F64 [8] and `cfg.ext`
F64 [16] (descriptor slots 8..23 by meaning).
`anuk_convert_llama_st(src_path, out_path, sk)` / `anuk_convert_llama_gg(src_path, out_path,
sk)` → 0 | -1: write the signed file from either door (*(1.10.3)* never over its
source or that source's `config.json`).
`anuk_llama_tula_import(path, pk, T_run, cfg)` → params | 0 (with a message): verify, check
the layout and the llama block (`cfg.ext`), pack. cfg: `anuk_llama_cfg_bytes()`.
`anuk_hf_is_llama(text)` / `anuk_gg_is_llama(r)` → 1 | 0: `convert`'s choice of path.

### Inspection — `src/inspect.cyr`
`anuk_inspect(path)` → tensor count | -1 · `anuk_enumerate(r)` · `anuk_verify(r,
pk)`. *(1.4.0)* `anuk_inspect_pk(path, pk)` → tensor count | -1 (missing or
malformed) | -2 (with `pk`: unsigned or a bad signature) — reads any size through
a private mapping · `anuk_pk_load(path)` → 32-byte public key | 0 ·
`anuk_print_meta(r)` → the metadata pair count. tula's own tables
(`__tula.meta__`, `__tula.names__`) are not counted or listed as tensors.

### Persistence — `src/nf4_store.cyr` (trust boundary)
`anuk_nf4_save(path, cfg, params, sk)` / `anuk_nf4_load(path, pk, cfg_out)` —
signed NF4 checkpoint (`"cfg"` + `TULA_DT_NF4` codes + INT8 scale codes + F64
superblock maxes); **load verifies Ed25519 and returns 0 on unsigned / wrong
key / tamper**, and *(1.2.1)* on a `cfg` tensor `ru_cfg_check` rejects, and
*(1.2.2)* on a file tula's strict validator rejects or any tensor not exactly
its layout's dtype and shape. The adapter loader applies the same checks and
returns -1; its meta rank must equal the caller's r.
`anuk_adapter_save(path, A, B, C, r, V, s, sk)` /
`anuk_adapter_load(path, pk, A_out, B_out, C, r, V, out_s)`. Round-trips are
bit-identical by contract (quantized data is discrete). `anuk_sk_load(path)`
*(1.1.1)* — load a 64 B seed||pk secret-key file (sigil's `ed25519_keypair` sk
layout = ifran's `operator.sk`); pk is the trailing 32 bytes (`sk + 32`);
returns 0 on an absent file, *(1.2.2)* on any file that isn't exactly 64 bytes,
and on one whose pk half isn't the public key of its seed half.

*(1.4.0)* `anuk_nf4_save_src(path, cfg, params, sk, src_path)` /
`anuk_adapter_save_src(path, A, B, C, r, V, s, sk, base_path)` — the savers, also
recording the input file (`src_path`: the model; `base_path`: the checkpoint the
adapter was trained over; 0 for none). Both savers now use tula's checked adds
and its streaming, crash-safe signed writer (no 2 GiB cap; strictly valid output)
and write **signed metadata** (tula 1.6, ADR 0008), derived from their inputs
only, so the same inputs give byte-identical files:

| Key | In | Value |
|---|---|---|
| `anukulana.kind` | both | `nf4-checkpoint` / `lora-adapter` |
| `anukulana.version` | both | the writer's version, `major.minor.patch` |
| `anukulana.layout` | checkpoint | `rupantara-gpt2` (the packed parameter layout) |
| `anukulana.config` | checkpoint | the cfg as JSON (`V`, `C`, `T`, `nh`, `nkv`, `NL`, `F`, `attn_bias`) |
| `anukulana.nf4` | checkpoint | the NF4 parameters as JSON (block 64, superblock 256) |
| `anukulana.adapter` | adapter | `{"C":…,"r":…,"V":…,"target":"lm_head"}` |
| `anukulana.source.{name,bytes,format,sha256}` | checkpoint (`_src`) | the model file: basename, size, `safetensors` / `gguf` / `tula` / `unknown`, SHA-256 hex |
| `anukulana.base.{name,bytes,format,sha256}` | adapter (`_src`) | the base checkpoint, likewise |
| `anukulana.source.quant` *(1.6.0)* | converted model | the source GGUF's block types (`Q8_0`, or a list such as `Q4_K,Q6_K`); absent for an unquantized source |
| `anukulana.packed` *(1.6.1)* | converted model | the block types kept packed (`Q8_0`: INT8 codes + an F16 `<name>.scale` sidecar; *(1.9.0)* `Q4_0`: INT4 + `.scale`; `Q4_1`: UINT4 + `.scale` + an F16 `<name>.min`), as a list such as `Q4_0,Q8_0`; the rest of `source.quant` is exact F32; absent when nothing is packed |

The key names are part of the file layout from 1.4.0; readers must tolerate keys
they don't know. The loaders still read the `"cfg"` tensor, not the metadata.

### Demo helpers — `src/lora_demo.cyr`
`anuk_frozen_features(cfg, params, tokens, T)` → f(T,C) — the frozen forward's
final-LN features, composed from rupantara's public ops (once-per-run).

## Out of freeze

- **The 1.2.2 additions, settled at 1.3.0.** Frozen above: `st_read_f64_range`,
  `st_entry_nbytes`, `ST_MAX_ELEMS`, `gg_read_f64_range`, `GG_MAX_ELEMS`,
  `anuk_decode_check`, `anuk_argmax_matches`. Made internal (renamed with a `_`):
  the demos' fixed token pattern (`_anuk_demo_tokens` / `_anuk_demo_targets`) and
  their shared head adapter (`_anuk_head_adapter_*`), which carries the demo
  knobs below (seed 20260704, init std 0.02).
- Everything `_`-prefixed (wideners, LE readers, print helpers, fuzz LCG).
- The demo training hyperparameters (steps/lr/r/seed inside `gpt2-lora` /
  `gpt2-qlora` / `gpt2-tula`) — the *gates* are frozen, the knobs are not.
- Checkpoint/adapter tensor **names** are frozen (`"cfg"`, `"base.nf4"`,
  `"base.nf4.scale.q8"`, `"base.nf4.scale.sup"`, `"lora.A"/"lora.B"/"lora.meta"`);
  additive tensors may appear in 1.x (readers must tolerate extras).
- **GGUF import** landed as **1.1.0** (2026-07-05): `gg_*` +
  `anuk_ggpt2_*` + the `gpt2-gguf` / `gpt2-cross` commands above are now part
  of the frozen surface.
