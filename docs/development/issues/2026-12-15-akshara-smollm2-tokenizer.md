# akshara must run SmolLM2's tokenizer: a digit-splitting pre-tokenizer, and a vocabulary with missing byte tokens

**Status:** 🟢 **RESOLVED by akshara 1.3.3 (2026-12-15).** anukulana declares `tag = "1.3.3"`
(`cyrius.lock` pins its commit `ee0c895`) and uses both new entries in `llama-text` (1.8.2).
**Filed:** 2026-12-15, from roadmap 1.8.x, bite 1.8.h (text in, text out for llama). The same
issue is filed in akshara as `docs/development/issues/2026-12-15-anukulana-smollm2-tokenizer.md`.

## Summary

Bite 1.8.h planned to run SmolLM2-135M's tokenizer through akshara's GPT-2-format loader "if its
pre-tokenizer matches". It does not, in two ways:

1. **The pre-tokenizer splits digits first.** SmolLM2's `tokenizer.json` reads `Sequence [Digits
   { individual_digits: true }, ByteLevel { use_regex: true, add_prefix_space: false }]`:
   every numeric character is a piece of its own before GPT-2's pattern runs.
2. **21 bytes have no single-byte token** (0x04 0x06 0x13 0x14 0x16 0x1d, 0xc0 0xc1, 0xf1 0xf2,
   0xf5..0xff), so `gpt2_tok_load` refuses the vocabulary (-4). HF's BPE, with no `unk_token`
   and no byte fallback, drops such a byte before the merges.

Tokenizing is akshara's (ADR 0001), so both belong there.

## Resolution

- **akshara 1.3.3:** `gpt2_tok_encode_digits` and `gpt2_tok_load_partial` (akshara's ADR 0003),
  gated on a 2,077-case fixture that HF tokenizers matches on every valid-UTF-8 case.
- **anukulana:** `llama-text` reads `tokenizer.json`, checks it is that tokenizer
  (`anuk_tok_json_load`), and encodes with `gpt2_tok_encode_digits`. Its gate,
  `tests/fixtures/llama_text_v1.tsv`, is HF's greedy SmolLM2, reproduced id for id through both
  doors.
- **Found on the way:** transformers 5.27.1's `AutoTokenizer` drops SmolLM2's `Digits` step (it
  builds a `GPT2Tokenizer` with a bare ByteLevel pre-tokenizer), so its prompt ids differ from
  the model's own tokenizer wherever an indent or a run of spaces meets a digit. Both oracles
  take their ids from HF tokenizers on `tokenizer.json`.
