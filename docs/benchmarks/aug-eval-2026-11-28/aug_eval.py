# Synthetic augmentation robustness + leave-one-product-out diagnostics.
# NOT held-out real-world accuracy: queries are derived from the same
# source photos as the references (content leakage, stated explicitly).
# Effective catalog size = 18 products. No threshold is selected here.
import json, time, io
import numpy as np
from PIL import Image, ImageEnhance
from ai_edge_litert.compiled_model import CompiledModel

MEAN = np.array([0.485,0.456,0.406], np.float32)
STD  = np.array([0.229,0.224,0.225], np.float32)

def prep(im):
    im = im.convert("RGB").resize((448,448), Image.BICUBIC)
    x = (np.asarray(im, np.float32)/255.0 - MEAN)/STD
    return np.ascontiguousarray(x.transpose(2,0,1)[None], np.float32)

model = CompiledModel.from_file("/downloads/dinov2_s_fp16.tflite")
def embed_im(im):
    inp = model.create_input_buffers(0); out = model.create_output_buffers(0)
    inp[0].write(prep(im)); model.run_by_index(0, inp, out)
    tok = out[0].read(1024*384, np.float32).reshape(1024,384)
    e = tok.mean(0); return e/np.linalg.norm(e)

refs = json.load(open("/downloads/refset/refs_final.json"))
ref_emb = json.load(open("/downloads/refset/reference_embeddings.json"))
ids = [r["code"] for r in refs]
names = {r["code"]: r["name"] for r in refs}
raw = ref_emb["embeddings"] if "embeddings" in ref_emb else ref_emb
E = {}
for c in ids:
    v = raw[c]
    if isinstance(v, dict): v = v["embedding"]
    E[c] = np.array(v, np.float32)

def variants(path):
    im = Image.open(path).convert("RGB")
    w,h = im.size
    vs = {}
    vs["crop85"] = im.crop((int(w*.075),int(h*.075),int(w*.925),int(h*.925)))
    vs["rot12"] = im.rotate(12, resample=Image.BICUBIC, fillcolor=(255,255,255))
    buf = io.BytesIO(); im.save(buf, "JPEG", quality=35); buf.seek(0)
    vs["jpg35"] = Image.open(buf).copy()
    vs["dark"] = ImageEnhance.Brightness(im).enhance(0.6)
    return vs

t0=time.time()
rows=[]          # per-variant: product, variant, top1 id/score, own rank, own score
lopo=[]          # leave-one-product-out: product, variant, top1 id/score
for c in ids:
    for vn, vim in variants(f"/downloads/refset/img/{c}.jpg").items():
        q = embed_im(vim)
        sims = sorted(((float(q@E[o]), o) for o in ids), reverse=True)
        own_rank = [i for i,(_,o) in enumerate(sims) if o==c][0]+1
        own_score = float(q@E[c])
        rows.append(dict(product=c, variant=vn, top1=sims[0][1], top1_score=sims[0][0],
                         own_rank=own_rank, own_score=own_score))
        # unknown simulation: product removed from catalog
        sims2 = sorted(((float(q@E[o]), o) for o in ids if o!=c), reverse=True)
        lopo.append(dict(product=c, variant=vn, false_top1=sims2[0][1], false_top1_score=sims2[0][0]))
dt=time.time()-t0

# Aggregate
n=len(rows)
top1 = sum(1 for r in rows if r["own_rank"]==1)
top3 = sum(1 for r in rows if r["own_rank"]<=3)
known_scores = [r["own_score"] for r in rows]
unk_scores = [r["false_top1_score"] for r in lopo]
overlap = (max(0.0, min(known_scores)), min(1.0, max(unk_scores)))
# how many unknown-query top scores exceed the LOWEST known own-score
fa = sum(1 for s in unk_scores if s >= min(known_scores))
# how many known queries score below the HIGHEST unknown score
fr = sum(1 for s in known_scores if s <= max(unk_scores))

per_product = {}
for r in rows:
    d = per_product.setdefault(r["product"], {"top1":0,"worst_rank":99,"n":0,"confusions":{}})
    d["n"]+=1
    if r["own_rank"]==1: d["top1"]+=1
    d["worst_rank"]=min(d["worst_rank"], r["own_rank"])
    if r["top1"]!=r["product"]:
        d["confusions"][r["top1"]] = d["confusions"].get(r["top1"],0)+1

report = dict(
  note="synthetic augmentation robustness + leave-one-product-out diagnostics; "
       "queries derived from reference photos (shared source content); "
       "effective catalog 18 products; no threshold selected",
  variants_per_product=4, total_queries=n, inference_seconds=round(dt,1),
  robustness=dict(top1=f"{top1}/{n}", top3=f"{top3}/{n}"),
  known_own_score=dict(min=round(min(known_scores),4), median=round(float(np.median(known_scores)),4), max=round(max(known_scores),4)),
  unknown_top1_score=dict(min=round(min(unk_scores),4), median=round(float(np.median(unk_scores)),4), max=round(max(unk_scores),4)),
  overlap=f"known min {min(known_scores):.4f} vs unknown max {max(unk_scores):.4f}",
  unknown_exceeding_lowest_known=f"{fa}/{len(unk_scores)}",
  known_below_highest_unknown=f"{fr}/{len(known_scores)}",
  per_product={c: dict(name=names[c], **per_product[c]) for c in ids},
)
json.dump(dict(report=report, rows=rows, lopo=lopo), open("/downloads/refset/augeval/aug_eval_results.json","w"), indent=1)
print(json.dumps(report, indent=1)[:2200])
