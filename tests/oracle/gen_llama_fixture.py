#!/usr/bin/env python3
"""Generate the llama-architecture HF-oracle fixture for anukulana's `llama-oracle` gate (1.8.x).

One-shot, DISPOSABLE-VENV tool (torch CPU + transformers + safetensors), like gen_fixture.py.
The fixture it writes is committed as test data; this script is committed for reproducibility
only. Python/torch is NEVER a build, run or test dependency of the sovereign binary.
Regenerate only if the fixture format, the checkpoint or the sequence set changes.

    python3 -m venv /tmp/oracle-venv
    /tmp/oracle-venv/bin/pip install torch --index-url https://download.pytorch.org/whl/cpu
    /tmp/oracle-venv/bin/pip install transformers safetensors
    /tmp/oracle-venv/bin/python gen_llama_fixture.py ~/models/smollm2-135m \\
        ../fixtures/llama_oracle_v1.bin
    /tmp/oracle-venv/bin/python gen_llama_fixture.py --f64 ~/models/smollm2-135m \\
        ../fixtures/llama_oracle_f64_v1.bin

The checkpoint is SmolLM2-135M (HuggingFaceTB/SmolLM2-135M, revision 93efa2f, Apache-2.0),
staged with its config.json. The bf16 weights widen exactly to f32 and f64, the values
anukulana widens to f64.

Two references:
- default: HF as people run it, in float32. The gap to anukulana's f64 forward is HF's fp32
  rounding (measured 2026-12-15: last-row maxrel 1.7e-5 worst of 3), gated at 1e-4.
- --f64: HF in float64 throughout. transformers keeps three float32 islands even in a
  float64 model: RoPE's cos/sin (LlamaRotaryEmbedding.forward), LlamaRMSNorm (it casts to
  float32) and eager attention's softmax (dtype=torch.float32). --f64 replaces those three
  with float64 versions of the same formulas. Measured: last-row maxrel 6.1e-14 worst of 3,
  gated at 1e-11. That pins the forward as the same math, to f64 round-off.

The token sequences are deterministic integer patterns (no tokenizer: the gate isolates the
FORWARD). All sequences share one T, so the Cyrius side imports once.

Fixture format v1 (little-endian), the same "ANUKFIX1" format as gen_fixture.py:
    u64  magic  = bytes "ANUKFIX1"
    u64  n_seqs
    per sequence:
        u64  T
        u64  V
        u64  tokens[T]        (input ids)
        u64  hf_argmax[T]     (HF argmax at every position)
        f64  last_logits[V]   (HF logits at the final position, fp32 -> f64 widen)
"""
import struct
import sys

import torch
from transformers import LlamaForCausalLM

T = 16


def seqs(V):
    return [
        [(i * 137 + 11) % V for i in range(T)],   # the pattern src/main.cyr's `llama` runs
        [(i * 977 + 3) % V for i in range(T)],
        [(i * 4099 + 257) % V for i in range(T)],
    ]


def load_f64(model_dir):
    """The model in float64, with transformers' three float32 islands replaced by float64."""
    import types
    from transformers.models.llama import modeling_llama as m

    def rms64(self, h):
        v = h.pow(2).mean(-1, keepdim=True)
        return self.weight * (h * torch.rsqrt(v + self.variance_epsilon))

    def eager64(module, query, key, value, attention_mask, scaling, dropout=0.0, **kw):
        ks = m.repeat_kv(key, module.num_key_value_groups)
        vs = m.repeat_kv(value, module.num_key_value_groups)
        w = torch.matmul(query, ks.transpose(2, 3)) * scaling
        if attention_mask is not None:
            w = w + attention_mask
        w = torch.nn.functional.softmax(w, dim=-1)
        return torch.matmul(w, vs).transpose(1, 2).contiguous(), w

    m.LlamaRMSNorm.forward = rms64
    m.eager_attention_forward = eager64
    model = LlamaForCausalLM.from_pretrained(model_dir, torch_dtype=torch.float64,
                                             attn_implementation="eager")
    cfg = model.config
    base = cfg.rope_parameters["rope_theta"] if hasattr(cfg, "rope_parameters") else cfg.rope_theta
    dim = cfg.hidden_size // cfg.num_attention_heads
    inv = 1.0 / (torch.tensor(float(base), dtype=torch.float64)
                 ** (torch.arange(0, dim, 2, dtype=torch.float64) / dim))

    def rope64(self, x, position_ids):
        freqs = position_ids[..., None].double() * inv
        emb = torch.cat((freqs, freqs), dim=-1)
        return emb.cos().to(x.dtype), emb.sin().to(x.dtype)

    rot = model.model.rotary_emb
    rot.forward = types.MethodType(rope64, rot)
    return model


def main() -> None:
    args = [a for a in sys.argv[1:] if a != "--f64"]
    f64 = len(args) != len(sys.argv) - 1
    if len(args) != 2:
        sys.exit("usage: gen_llama_fixture.py [--f64] <model_dir> <out.bin>")
    model_dir, out = args
    torch.manual_seed(0)
    if f64:
        model = load_f64(model_dir)
    else:
        model = LlamaForCausalLM.from_pretrained(model_dir, torch_dtype=torch.float32)
    model.eval()
    V = model.config.vocab_size
    with open(out, "wb") as f:
        f.write(b"ANUKFIX1")
        ss = seqs(V)
        f.write(struct.pack("<Q", len(ss)))
        for toks in ss:
            with torch.no_grad():
                logits = model(input_ids=torch.tensor([toks])).logits[0]  # (T, V)
            am = logits.argmax(dim=-1).tolist()
            f.write(struct.pack("<Q", len(toks)))
            f.write(struct.pack("<Q", V))
            f.write(struct.pack(f"<{len(toks)}Q", *toks))
            f.write(struct.pack(f"<{len(am)}Q", *am))
            f.write(logits[-1].to(torch.float64).numpy().tobytes())
            top2 = torch.topk(logits, 2, dim=-1).values
            margin = (top2[:, 0] - top2[:, 1]).min().item()
            print(f"seq T={len(toks)} argmax[-1]={am[-1]} min top-2 margin {margin:.4f} "
                  f"last-logit range [{logits[-1].min():.3f}, {logits[-1].max():.3f}]")
    print(f"wrote {out}: {len(ss)} seqs, T={T}, V={V}")


if __name__ == "__main__":
    main()
