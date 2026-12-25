# The ML Kit Flutter plugin references optional scripts that FORGE does not use.
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# R8 minification is enabled for release builds. ML Kit and the barcode
# scanner load native pipelines and some classes reflectively; keep their
# public surface intact (their AAR consumer rules cover the rest).
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-dontwarn com.google.mlkit.**
