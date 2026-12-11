import sys, os, json
sys.path.insert(0, '/tmp/emb_env')
import torch, torchvision
from PIL import Image

torch.set_num_threads(2)
weights = torchvision.models.MobileNet_V3_Small_Weights.DEFAULT
model = torchvision.models.mobilenet_v3_small(weights=weights).eval()
# embedding = output of the avgpool over backbone features (pre-classifier)
feats = {}
def hook(m, i, o): feats['x'] = torch.nn.functional.adaptive_avg_pool2d(o, 1).flatten(1)
model.avgpool.register_forward_hook(hook)
pre = weights.transforms()

def embed(path):
    img = pre(Image.open(path).convert('RGB')).unsqueeze(0)
    with torch.no_grad():
        _ = model(img)
    v = feats['x'][0]
    return v / v.norm()

catalog = {
  'Tupperware (CC BY-SA 3.0 es, Commons: Tupperware-PP.jpg)': 'catalog/tupperware_pp.jpg',
  'Tupperware (CC BY-SA 3.0, Commons: Tupperware plastic containers.jpeg)': 'catalog/tupperware_containers.jpg',
  'Borosil logo (PD, Commons: Borosil Logo.svg)': 'catalog/borosil_logo.png',
  'Termoverken flask (CC BY-SA 4.0, Commons)': 'catalog/thermos_termoverken.jpg',
  'vacuum flask collection (CC BY-SA 3.0, Commons)': 'catalog/vacuum_flasks.jpg',
}
queries = {
  'USER BOTTLE full (Milton per user, NOT in catalog)': 'queries/user_bottle_1280.jpg',
  'USER BOTTLE label crop (Milton worn sticker)': 'queries/user_bottle_crop.jpg',
  'USER SNACK box (non-bottle unknown)': 'queries/snack_1280.jpg',
  'HOLDOUT Tupperware bowl (CC BY-SA 4.0, positive control)': 'queries/tupperware_bowl_holdout.jpg',
}
ABSTAIN = 0.30  # a-priori cosine threshold, chosen before seeing results
cemb = {k: embed(v) for k, v in catalog.items()}
print(f"ABSTAIN threshold (a-priori): {ABSTAIN}\n")
for q, p in queries.items():
    qv = embed(p)
    sims = sorted(((float((qv*cv).sum()), k) for k, cv in cemb.items()), reverse=True)
    print(f"=== {q}")
    for s, k in sims[:3]:
        print(f"  {s:.3f}  {k}")
    verdict = 'ABSTAIN (below threshold - do not claim a brand)' if sims[0][0] < ABSTAIN else f"top candidate above threshold (similarity {sims[0][0]:.3f}, NOT a probability of correctness)"
    print(f"  -> {verdict}\n")
