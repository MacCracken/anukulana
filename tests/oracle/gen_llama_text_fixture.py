#!/usr/bin/env python3
"""Generate tests/fixtures/llama_text_v1.tsv: HF transformers' greedy SmolLM2-135M continuations
of fixed prompts, which `llama-text --ids` must reproduce id for id (tests/oracle/text_gate.sh
with the llama-text command). The llama counterpart of gen_text_fixture.py (GPT-2).

One-shot, DISPOSABLE-VENV tool. The fixture is committed as test data; this script is committed
for reproducibility only. Python is never a build, run or test dependency.

    /tmp/oracle-venv/bin/python -I tests/oracle/gen_llama_text_fixture.py ~/models/smollm2-135m \\
        tests/fixtures/llama_text_v1.tsv

The directory holds HuggingFaceTB/SmolLM2-135M at revision 93efa2f097d58c2a74874c7e644dbc9b0cee75a2:
config.json, model.safetensors and tokenizer.json. Its tokenizer splits every digit before
GPT-2's pattern (akshara's gpt2_tok_encode_digits), so several prompts hold numbers. SmolLM2
learned no merge that touches a digit, so the split rarely changes the ids; "list" is a prompt
where it does (the indent before a digit is its own piece), and so catches a text path that
skips it.

The prompt ids come from HF tokenizers running the model's own tokenizer.json, not from
transformers: transformers 5.27.1's AutoTokenizer loads SmolLM2's as a GPT2Tokenizer whose
pre-tokenizer is a bare ByteLevel, silently dropping the Digits step (on "list" it gives
"\n   ", " ", "1" where tokenizer.json gives "\n    ", "1"). The script asserts that the two
still disagree there, so a transformers that stops dropping it is noticed.

Greedy is run step by step (argmax of the last logits, no sampling), in float32 and again in
float64 throughout (the three float32 islands transformers keeps, RoPE, RMSNorm and the
softmax, replaced as gen_llama_fixture.py --f64 does); the script refuses to write unless both
agree. Each line records the smallest top-1 - top-2 logit margin over its float32 steps.

Fixture format (gen_text_fixture.py's): '#' lines are comments; every other line is
    name <TAB> prompt as hex <TAB> "<prompt ids> | <generated ids>" <TAB> min margin
"""
import sys

import tokenizers
import torch
import transformers
from tokenizers import Tokenizer
from transformers import AutoTokenizer, LlamaForCausalLM

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from gen_llama_fixture import load_f64  # noqa: E402

src, dst = sys.argv[1], sys.argv[2]
N_NEW = 20
PROMPTS = [
    ("capital", "The capital of France is"),
    ("year", "In 1859, the novel"),
    ("count", "1, 2, 3, 4, 5,"),
    ("code", "def fibonacci(n):\n    "),
    ("recipe", "To bake bread you need 500 grams of flour and"),
    ("list", "Shopping list:\n    1. Milk\n    2."),
]
tok = Tokenizer.from_file(src + "/tokenizer.json")
EOT = tok.token_to_id("<|endoftext|>")


def encode(p):
    return tok.encode(p).ids


tf_ids = AutoTokenizer.from_pretrained(src)(PROMPTS[-1][1]).input_ids
assert tf_ids != encode(PROMPTS[-1][1]), "transformers now applies SmolLM2's Digits step"


def greedy(model, ids):
    cur = list(ids)
    margins = []
    with torch.no_grad():
        for _ in range(N_NEW):
            logits = model(torch.tensor([cur])).logits[0, -1]
            top = torch.topk(logits, 2)
            margins.append(float(top.values[0] - top.values[1]))
            nxt = int(top.indices[0])
            cur.append(nxt)
            if nxt == EOT:
                break
    return cur[len(ids):], min(margins)


m32 = LlamaForCausalLM.from_pretrained(src, torch_dtype=torch.float32).eval()
r32 = [greedy(m32, encode(p)) for _, p in PROMPTS]
m64 = load_f64(src).eval()
r64 = [greedy(m64, encode(p)) for _, p in PROMPTS]
lines = [
    "# HF transformers %s, torch %s, prompt ids from HF tokenizers %s on tokenizer.json;"
    % (transformers.__version__, torch.__version__, tokenizers.__version__),
    "# SmolLM2-135M at revision 93efa2f097d58c2a74874c7e644dbc9b0cee75a2;",
    "# greedy, %d new tokens at most; float32 and float64 throughout agree on every id" % N_NEW,
]
for k, (name, p) in enumerate(PROMPTS):
    (g32, mg), (g64, _) = r32[k], r64[k]
    assert g32 == g64, (name, g32, g64)
    pids = encode(p)
    ids = " ".join(map(str, pids)) + " | " + " ".join(map(str, g32))
    lines.append("%s\t%s\t%s\t%.4f" % (name, p.encode("utf-8").hex(), ids, mg))
open(dst, "w").write("\n".join(lines) + "\n")
print("\n".join(lines))
for k, (name, p) in enumerate(PROMPTS):
    print(name, repr(p + tok.decode(r32[k][0], skip_special_tokens=False)))
