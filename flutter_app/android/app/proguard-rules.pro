# Flutter & Application
-keep class com.bhojanos.customer.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Google Maps & Play Services
-keep class com.google.android.gms.maps.** { *; }
-keep class com.google.maps.android.** { *; }

# Cashfree Payment Gateway SDK
-keep class com.cashfree.** { *; }
-dontwarn com.cashfree.**

# Firebase / Crashlytics
-keepattributes SourceFile,LineNumberTable
-keep public class * extends java.lang.Exception

# Flutter deferred components (not used)
-dontwarn com.google.android.play.core.**
