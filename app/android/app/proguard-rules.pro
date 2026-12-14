# Release builds are shrunk by R8 (the Flutter Gradle plugin adds this file to its rules).
#
# Google's document scanner (play-services-mlkit-document-scanner, through the
# google_mlkit_document_scanner plugin) ships no keep rules: R8 removed parts of its client and
# GmsDocumentScanning.getClient() failed with a NullPointerException (Objects.requireNonNull) in
# the release APK, while the same code works unshrunk. Keep ML Kit and its Play services
# internals as they are.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.gms.common.internal.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_**
