# google_mlkit_text_recognition references all script recognizer classes but
# bundles only Latin; Japanese is added in app dependencies. The remaining
# scripts are never selected by this app.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.korean.**
