# anukulana

**अनुकूलन — adaptation.**

`anukulana` is AGNOS's sovereign **Type-3 "Pre-Trained" reference** — the proof
that AGNOS is *sovereign from the metal up **and** interoperable with the world's
weights*. It imports a real pretrained checkpoint, runs its forward on **rosnet**
through **rupantara**'s transformer blocks, and adapts it (**LoRA → QLoRA/NF4**).
A Cyrius reference binary (like attn11 / tarka).

**Scope:** import + run + adapt. It **consumes** the pieces, it doesn't reinvent
them: the weight **format** is `tula`; the transformer **forward** is `rupantara`;
**tensors** are `rosnet`; the **tokenizer** is `akshara`. Foreign quantized-import
(NF4) lives here (**not** tentib, which is QAT-from-scratch).

## Status

**1.10.4 — STABLE: the Type-3 reference, frozen at 1.0.0 + the GGUF door + text in, text out + the llama architecture** ([`docs/api.md`](docs/api.md) +
[`STABILITY.md`](STABILITY.md); parsers fuzz-gated, audited —
[`SECURITY.md`](SECURITY.md) and the 2026-11-09 P(-1) sweep,
[`docs/audit/2026-11-09-audit.md`](docs/audit/2026-11-09-audit.md); benchmarks captured). The charter (import → run →
match → adapt → persist), as built across 0.2.0–0.5.0: `gpt2` imports a real **GPT-2-small safetensors** and runs it on
**rupantara** (batch == KV-decode bit-identical); `gpt2-oracle` gates the
forward against a **committed HF-reference fixture** (argmax identical ×48,
maxrel ≤ 1e-5 — torch ran once in a disposable venv, never a dependency;
`make fidelity`); `gpt2-lora` fine-tunes a **LoRA head adapter** over the
frozen base (FD-gated dA/dB via two rosnet `linear_bwd` passes + hand-derived
Adam — argmax 8/8, base bit-frozen); `gpt2-qlora` runs **QLoRA** (the 124M base
NF4-quantized via **tula's codec** + local double-quant, adapter recovers 8/8
over the 4-bit base); and `gpt2-tula` **persists it all**: a sigil-signed
63.8 MB NF4 checkpoint + 3.3 MB adapter, both round-tripping **bit-identical**
with wrong-key/tampered files rejected (1.1.1: `--sk <operator.sk>` signs with
a real operator key — ifran's `store add` records **`verified`** end-to-end). **The post-1.0 headline shipped as
1.1.0 (2026-07-05): GGUF import** — a sovereign GGUF v2/v3 parser (llama.cpp's format)
plus the `blk.N.*` GPT-2 mapping; `gpt2-gguf` runs the real checkpoint through
the second foreign door, and `gpt2-cross` proves **both doors bit-identical**
(123.6M packed params / 402k logits, 0 diffs). The GGUF door now reads llama.cpp's
quantized files: the legacy block types (Q4_0, Q4_1, Q5_0, Q5_1, Q8_0; 1.6.0) and the
K-quants (Q2_K … Q6_K, so `Q4_K_M` and the other standard mixes; 1.6.1),
each exactly as ggml dequantizes it; `gpt2-qgguf` reports the drift. *1.6.2:* `gpt2-text`
takes a text prompt and continues it greedily — GPT-2's tokenizer through akshara,
HF transformers' greedy continuations reproduced id for id (`make text-gate`). *1.7.0:* onto
rupantara 0.7.1 and its public layout names, every real-checkpoint output unchanged. *1.8.0:* the
**llama architecture** through both doors (`llama`, `llama-gguf`, `llama-cross`, `llama-oracle`):
SmolLM2-135M and TinyLlama-1.1B match HF's forward to f64 round-off when HF computes in float64,
argmax-exact against HF in float32, and their safetensors and llama.cpp GGUF imports are
bit-identical. *1.8.1:* quantized llama GGUF (`llama-qgguf`, every file equal to ggml's own
dequantization), LoRA / QLoRA over llama (`llama-lora`, `llama-qlora`), and llama persistence
(`convert` to a signed tula file from either door, `llama-load`). *1.8.2:* text in, text out for
llama (`llama-text`): SmolLM2's own `tokenizer.json` through akshara 1.3.3, HF transformers'
greedy continuations reproduced id for id through both doors (`make llama-text`). *1.8.3:* the
dependencies caught up (tula 1.13.0, sigil 3.14.6): every output unchanged, and signed writes and
verified loads 2.6–3.8× faster on sigil's SHA-512. *1.9.0:* `convert` keeps Q4_0 and Q4_1 packed
(tula's INT4 / UINT4 with F16 block scales), as it keeps Q8_0: a Q4_0 GPT-2 converts to a 73.1 MB
signed file instead of 497.8 MB, still loading bit-identical to the GGUF. *1.10.0:* `gpt2-qgguf` /
`llama-qgguf --text` measure a quantized file's drift on real prompts (top-1 agreement, KL, the
agreement by the reference's own confidence, free-running divergence). Across 20 files, a token
flips almost only where the unquantized model was already unsure. *1.10.4:* both text commands
read a prompt in about half the time, with the same output. See
[`docs/development/roadmap.md`](docs/development/roadmap.md). The Cyrius pin and
the dependency tags are in [`cyrius.cyml`](cyrius.cyml); the CHANGELOG records
each move.

## Build & test

```sh
make build   # cyrius build src/main.cyr build/anukulana
make test    # tests/tcyr/*.tcyr
make lint && make fmt-check && make vet && make doc   # the quality gates
make bench   # import hot-path benchmarks (docs/benchmarks.md)
./build/anukulana        # prints usage
```

## The headline (M2) — ✅ DONE (0.3.0)

Import a GPT-2-small checkpoint → map onto rupantara's layout → **produce correct
logits on rosnet**, matched against the reference implementation. That moment is
the "sovereign AND interoperable" proof — **landed**: HF's greedy stream reproduced
exactly, logits within fp32 rounding. See the CHANGELOG (0.3.0); what's next is in the
[roadmap](docs/development/roadmap.md).

## Ecosystem

Gap #1's importer. See the AGNOS planning docs `type3-weight-import.md` +
`software-port-path.md`. Depends on `tula` (the weight format), `rupantara` (the
forward), `rosnet` (tensors), `sigil` (Ed25519) and `akshara` (the tokenizer: its
pretrained-GPT-2 profile, for `gpt2-text`).

## License

GPL-3.0-only.
