import json
from refmatch import Embedder, ReferenceIndex, state
refs=json.load(open("/downloads/refset/refs_final.json"))
emb=Embedder("/downloads/dinov2_s_fp16.tflite")
idx=ReferenceIndex(emb)
for p in refs:
    idx.add(p["code"], p["name"], p["file"],
            "https://world.openfoodfacts.org/product/"+p["code"])
idx.build()

# 1) Leave-one-out over the reference set (measures cross-product separation only)
loo_top1=0; margins=[]
for p in refs:
    r=idx.query(p["file"], topk=3, exclude_id=p["code"])
    # LOO positive = same product is excluded, so check: is any same-name/brand near?
    margins.append(state(r))
# LOO here measures nearest-NEIGHBOR structure; report distribution
import numpy as np
tops=[m["top"] for m in margins]; margs=[m["margin"] for m in margins]
print("LOO nearest-other-product similarity: min %.3f median %.3f max %.3f" % (min(tops), float(np.median(tops)), max(tops)))
print("LOO margin(top-second): min %.3f median %.3f" % (min(margs), float(np.median(margs))))

# 2) Real-condition queries: user's own photos (identity: snack known from visual+fixture lead; bottle = no food reference expected)
for label, path, lead in [
    ("user_snack", "/downloads/image-e5685226.jpg", "fixture barcode 4543112882783 (unscanned lead)"),
    ("user_bottle", "/downloads/image-a5a0633c.jpg", None)]:
    r=idx.query(path, topk=3)
    print("\nQUERY", label, "| identity lead:", lead or "none")
    for it,s in r:
        conflict = "CONFLICT-WITH-LEAD" if (lead and it["id"]!="4543112882783" and r.index((it,s))==0) else ""
        print("  %.4f %s %s %s" % (s, it["id"], it["name"][:45], conflict))
    print("  state:", state(r))
json.dump({p["code"]:p for p in refs}, open("/downloads/refset/index_manifest.json","w"), indent=1)
