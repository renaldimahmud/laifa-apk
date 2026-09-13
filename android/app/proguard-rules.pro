-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
-keep class io.flutter.embedding.** { *; }

# Flutter Play Store Deferred Components missing classes rules
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**
-keep class com.google.android.play.core.** { *; }

# Keep Notification Services
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class io.flutter.plugins.firebase.** { *; }
-keep class * extends io.flutter.plugin.common.PluginRegistry$PluginRegistrantCallback { *; }
-keep class * extends android.app.Service { *; }

# Keep local notification receivers & scheduled alarms
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver { *; }
-keep class com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
