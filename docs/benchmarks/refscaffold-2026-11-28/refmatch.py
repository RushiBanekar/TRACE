"""Food reference-retrieval scaffold (host-side calibration harness).
Generic interface: ReferenceSource protocol; OFFSource impl. Embedding index +
ranked candidates + evidence-state reporting (match candidate / candidates /
unknown). Identity leads (barcode/OCR) are reported in PARALLEL with visual
ranking and conflicts are flagged, never merged into a confidence number.
No cosine->percent conversion anywhere."""
import json, numpy as np
from PIL import Image
from ai_edge_litert.compiled_model import CompiledModel

MEAN=np.array([0.485,0.456,0.406],np.float32); STD=np.array([0.229,0.224,0.225],np.float32)

class Embedder:
    def __init__(self, model_path): self.m=CompiledModel.from_file(model_path)
    def embed(self, path):
        im=Image.open(path).convert("RGB").resize((448,448),Image.BICUBIC)
        x=(np.asarray(im,np.float32)/255.0-MEAN)/STD
        x=np.ascontiguousarray(x.transpose(2,0,1)[None],np.float32)
        i=self.m.create_input_buffers(0); o=self.m.create_output_buffers(0)
        i[0].write(x); self.m.run_by_index(0,i,o)
        t=o[0].read(1024*384,np.float32).reshape(1024,384)
        e=t.mean(0); return e/np.linalg.norm(e)

class ReferenceIndex:
    """Generic: any source that yields (product_id, name, image_path, attribution)."""
    def __init__(self, embedder): self.e=embedder; self.items=[]; self.E=None
    def add(self, pid, name, path, attribution):
        self.items.append({"id":pid,"name":name,"path":path,"attr":attribution})
    def build(self):
        self.E=np.stack([self.e.embed(it["path"]) for it in self.items])
    def query(self, path, topk=3, exclude_id=None):
        q=self.e.embed(path)
        sims=self.E@q
        order=np.argsort(-sims)
        out=[]
        for j in order:
            if exclude_id and self.items[j]["id"]==exclude_id: continue
            out.append((self.items[j], float(sims[j])))
            if len(out)==topk: break
        return out

def state(ranked):
    """Evidence state from geometry only; no correctness percent."""
    top=ranked[0][1]; second=ranked[1][1] if len(ranked)>1 else -1.0
    margin=top-second
    return {"top":round(top,4), "second":round(second,4), "margin":round(margin,4)}
