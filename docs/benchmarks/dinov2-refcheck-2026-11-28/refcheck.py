import numpy as np
from PIL import Image
from ai_edge_litert.compiled_model import CompiledModel

MEAN=np.array([0.485,0.456,0.406],np.float32); STD=np.array([0.229,0.224,0.225],np.float32)
def prep(p):
    im=Image.open(p).convert("RGB").resize((448,448),Image.BICUBIC)
    x=(np.asarray(im,np.float32)/255.0-MEAN)/STD
    return np.ascontiguousarray(x.transpose(2,0,1)[None],np.float32)
m=CompiledModel.from_file("/downloads/dinov2_s_fp16.tflite")
def emb(p):
    i=m.create_input_buffers(0); o=m.create_output_buffers(0)
    i[0].write(prep(p)); m.run_by_index(0,i,o)
    t=o[0].read(1024*384,np.float32).reshape(1024,384)
    e=t.mean(0); return e/np.linalg.norm(e)
imgs={
 "user_snack_photo":      "/downloads/image-e5685226.jpg",
 "user_bottle_photo":     "/downloads/image-a5a0633c.jpg",
 "off_chocobi_ref":       "/downloads/chocobi_off_front.jpg",
 "off_nutella_ref":       "/downloads/nutella_off_front.jpg",
}
E={k:emb(v) for k,v in imgs.items()}
print("cosine matrix:")
ks=list(E)
print("%18s"%"", *["%16s"%k for k in ks])
for a in ks:
    print("%18s"%a, *["%16.4f"%float(E[a]@E[b]) for b in ks])
