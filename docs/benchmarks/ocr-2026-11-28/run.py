import sys, json, time
sys.path.insert(0, '/tmp/pp_env')
from paddleocr import PaddleOCR

def run(ocr, path, label):
    t0 = time.time()
    res = ocr.predict(path)
    dt = time.time() - t0
    out = []
    for r in res:
        for txt, score in zip(r.get('rec_texts', []), r.get('rec_scores', [])):
            out.append({'text': txt, 'score': round(float(score), 3)})
    print(f"=== {label}: {len(out)} lines, {dt:.1f}s ===")
    for o in out:
        print(f"{o['score']:.3f}  {o['text']}")
    return out

# English/multilingual-Latin pass: PP-OCRv5 mobile models (deployment-realistic)
ocr = PaddleOCR(text_detection_model_name='PP-OCRv5_mobile_det',
                text_recognition_model_name='PP-OCRv5_mobile_rec',
                lang='en', use_doc_orientation_classify=False,
                use_doc_unwarping=False, use_textline_orientation=False, enable_mkldnn=False, cpu_threads=2,
                device='cpu')
for p, label in [('/tmp/ocrbench/snack_1280.jpg','snack'), ('/tmp/ocrbench/bottle_1280.jpg','bottle')]:
    run(ocr, p, f'{label} en-mobile')
