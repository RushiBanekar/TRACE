import sys, time
sys.path.insert(0, '/tmp/pp_env')
from paddleocr import PaddleOCR

def run(ocr, path, label):
    t0 = time.time(); res = ocr.predict(path); dt = time.time() - t0
    n = 0
    print(f"=== {label}, {dt:.1f}s ===")
    for r in res:
        for txt, score in zip(r.get('rec_texts', []), r.get('rec_scores', [])):
            n += 1; print(f"{float(score):.3f}  {txt}")
    if n == 0: print("(no text found)")

# Japanese mobile rec on snack
ocr_j = PaddleOCR(text_detection_model_name='PP-OCRv5_mobile_det',
                  text_recognition_model_name='japan_PP-OCRv3_mobile_rec',
                  lang='japan', use_doc_orientation_classify=False,
                  use_doc_unwarping=False, use_textline_orientation=False,
                  enable_mkldnn=False, cpu_threads=2, device='cpu')
run(ocr_j, '/tmp/ocrbench/snack_1280.jpg', 'snack ja-mobile')

# Server (larger) rec on bottle at 1280
ocr_s = PaddleOCR(text_detection_model_name='PP-OCRv5_mobile_det',
                  text_recognition_model_name='PP-OCRv5_server_rec',
                  lang='en', use_doc_orientation_classify=False,
                  use_doc_unwarping=False, use_textline_orientation=True,
                  enable_mkldnn=False, cpu_threads=2, device='cpu')
run(ocr_s, '/tmp/ocrbench/bottle_1280.jpg', 'bottle en-server+orient')
