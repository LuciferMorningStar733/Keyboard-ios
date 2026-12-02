"""Compact, deterministic SymSpell-style prefix-delete index (no network).

Two deletes on seven-letter prefixes. Sorted FNV-1a hashes + UInt32 word IDs
are memory-mapped by Swift, avoiding a large heap dictionary in the extension.
Every lookup is verified with full-word Damerau distance, so collisions cannot
produce unvalidated suggestions. Word IDs use exactly the engine's sort order.
"""
from pathlib import Path
import hashlib, struct
root = Path(__file__).resolve().parents[1]
text = (root/'Resources/en.txt').read_bytes()
pairs = [(w, int(c)) for w,c in (line.split() for line in text.decode().splitlines())]
pairs.sort(key=lambda x:(-x[1], x[0]))
def variants(word):
    seen={word}; level={word}
    for _ in range(2):
        level={w[:i]+w[i+1:] for w in level for i in range(len(w))}
        seen.update(level)
    return seen

def fnv(text):
    h=14695981039346656037
    for b in text.encode(): h=((h^b)*1099511628211)&0xffffffffffffffff
    return h
entries=[]
for i,(word,count) in enumerate(pairs):
    for h in {fnv(v) for v in variants(word[:7]) if v}: entries.append((h,i))
entries.sort()
path=root/'Resources/deletes.bin'
with path.open('wb') as f:
    f.write(b'RKSYM001'+hashlib.sha256(text).digest()+struct.pack('<I',len(entries)))
    for h,i in entries: f.write(struct.pack('<QI',h,i))
print(f'{len(entries):,} delete records, {path.stat().st_size:,} bytes')
