# Flutter Play Store Split / Deferred Components (abaikan peringatan class opsional)
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**

# Agora RTC rules
-keep class io.agora.** { *; }
-dontwarn io.agora.**

# Supabase & Flutter rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Firebase & Google rules
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Mobile Scanner & Camera
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
