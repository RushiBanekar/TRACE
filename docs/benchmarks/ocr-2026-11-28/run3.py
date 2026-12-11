import sys, time
sys.path.insert(0, '/tmp/pp_env')
from paddleocr import PaddleOCR
ocr = PaddleOCR(text_detection_model_name='PP-OCRv5_server_det',
                text_recognition_model_name='PP-OCRv5_server_rec',
                lang='en', use_doc_orientation_classify=False,
                use_doc_unwarping=True, use_textline_orientation=True,
                enable_mkldnn=False, cpu_threads=2, device='cpu')
t0 = time.time(); res = ocr.predict('/tmp/ocrbench/bottle_1280.jpg'); dt = time.time() - t0
n = 0
print(f"=== bottle server det+rec + unwarping, {dt:.1f}s ===")
for r in res:
    for txt, score in zip(r.get('rec_texts', []), r.get('rec_scores', [])):
        n += 1; print(f"{float(score):.3f}  {txt}")
if n == 0: print("(no text found)")
