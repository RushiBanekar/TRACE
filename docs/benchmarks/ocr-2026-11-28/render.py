import sys, os
sys.path.insert(0, '/tmp/pp_env')
from paddleocr import PaddleOCR
ocr = PaddleOCR(text_detection_model_name='PP-OCRv5_mobile_det',
                text_recognition_model_name='PP-OCRv5_mobile_rec',
                lang='en', use_doc_orientation_classify=False,
                use_doc_unwarping=False, use_textline_orientation=False,
                enable_mkldnn=False, cpu_threads=2, device='cpu')
os.makedirs('/tmp/ocrbench/renders', exist_ok=True)
for path, tag in [('/tmp/ocrbench/snack_1280.jpg','snack'), ('/tmp/ocrbench/bottle_1280.jpg','bottle'), ('/tmp/ocrbench/bottle_label_crop.jpg','bottle_crop')]:
    res = ocr.predict(path)
    for r in res:
        r.save_to_img(f'/tmp/ocrbench/renders/{tag}')
    print(tag, 'rendered')
