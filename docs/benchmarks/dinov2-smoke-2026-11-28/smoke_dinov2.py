import time, resource
import numpy as np
from PIL import Image
from ai_edge_litert.compiled_model import CompiledModel

MEAN = np.array([0.485,0.456,0.406], np.float32)
STD  = np.array([0.229,0.224,0.225], np.float32)

def prep(path):
    im = Image.open(path).convert("RGB").resize((448,448), Image.BICUBIC)
    x = (np.asarray(im, np.float32)/255.0 - MEAN)/STD
    return np.ascontiguousarray(x.transpose(2,0,1)[None], np.float32)  # [1,3,448,448]

model = CompiledModel.from_file("/downloads/dinov2_s_fp16.tflite")

def embed(path):
    inp = model.create_input_buffers(0); out = model.create_output_buffers(0)
    inp[0].write(prep(path))
    t0=time.time(); model.run_by_index(0, inp, out); dt=time.time()-t0
    tok = out[0].read(1024*384, np.float32).reshape(1024,384)
    emb = tok.mean(0); emb /= np.linalg.norm(emb)
    return emb, tok, dt

e1,t1,dt1 = embed("/downloads/image-e5685226.jpg")   # snack pack
e2,t2,dt2 = embed("/downloads/image-a5a0633c.jpg")   # bottle
e1b,_,_ = embed("/downloads/image-e5685226.jpg")     # determinism re-run

print("output tokens shape:", t1.shape, "finite:", bool(np.isfinite(t1).all()))
print("inference time s: %.2f / %.2f (CPU, sandbox box)" % (dt1, dt2))
print("determinism cosine(same image twice): %.6f" % float(e1 @ e1b))
print("cross-image cosine(snack vs bottle): %.4f" % float(e1 @ e2))
print("peak RSS MB:", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss//1024)
