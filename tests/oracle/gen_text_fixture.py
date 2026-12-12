#!/usr/bin/env python3
"""Generate tests/fixtures/gpt2_text_v1.tsv: HF transformers' greedy GPT-2 continuations of
fixed prompts, which `gpt2-text --ids` must reproduce id for id (tests/oracle/text_gate.sh).

One-shot, DISPOSABLE-VENV tool. The fixture is committed as test data; this script is
committed for reproducibility only. Python is never a build, run or test dependency.

    python3 -m venv /tmp/oracle-venv
    /tmp/oracle-venv/bin/pip install torch --index-url https://download.pytorch.org/whl/cpu
    /tmp/oracle-venv/bin/pip install transformers safetensors
    /tmp/oracle-venv/bin/python -I tests/oracle/gen_text_fixture.py ~/models/gpt2 \
        tests/fixtures/gpt2_text_v1.tsv

The directory holds openai-community/gpt2 at revision 607a30d783dfa663caf39e06633721c8d4cfcd7e:
config.json, model.safetensors, vocab.json and merges.txt.

Greedy is run step by step (argmax of the last logits, no sampling, no cache tricks), in
float32 and again in float64; the script refuses to write unless both agree. Each line also
records the smallest top-1 - top-2 logit margin over its steps, so a near-tie is visible.

Fixture format: '#' lines are comments; every other line is
    name <TAB> prompt as hex <TAB> "<prompt ids> | <generated ids>" <TAB> min margin
"""
import sys

import torch
import transformers
from transformers import GPT2LMHeadModel, GPT2TokenizerFast

src, dst = sys.argv[1], sys.argv[2]
N_NEW = 20
PROMPTS = [
    ("name", "Hello, my name is"),
    ("capital", "The capital of France is"),
    ("code", "def fibonacci(n):\n    "),
    ("novel", "In 1859, the novel"),
]
tok = GPT2TokenizerFast.from_pretrained(src)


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
            if nxt == 50256:
                break
    return cur[len(ids):], min(margins)


runs = {}
for dt in (torch.float32, torch.float64):
    model = GPT2LMHeadModel.from_pretrained(src, torch_dtype=dt).eval()
    runs[dt] = [greedy(model, tok(p).input_ids) for _, p in PROMPTS]
lines = [
    "# HF transformers %s, torch %s; GPT-2 at revision 607a30d783dfa663caf39e06633721c8d4cfcd7e;"
    % (transformers.__version__, torch.__version__),
    "# greedy, %d new tokens at most; float32 and float64 agree on every id" % N_NEW,
]
for k, (name, p) in enumerate(PROMPTS):
    (g32, m32), (g64, _) = runs[torch.float32][k], runs[torch.float64][k]
    assert g32 == g64, (name, g32, g64)
    pids = tok(p).input_ids
    ids = " ".join(map(str, pids)) + " | " + " ".join(map(str, g32))
    lines.append("%s\t%s\t%s\t%.4f" % (name, p.encode("utf-8").hex(), ids, m32))
open(dst, "w").write("\n".join(lines) + "\n")
print("\n".join(lines))
