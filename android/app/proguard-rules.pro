# Google ML Kit text recognition: only the Latin model is bundled. The plugin
# references the optional script recognisers (Chinese, Devanagari, Japanese,
# Korean), which are intentionally not included.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
