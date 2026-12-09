# Official workaround for Google Navigation SDK Android 8.1.0, issue 586824094.
# Remove or replace these rules when upgrading the SDK.
-keep class com.google.android.libraries.navigation.internal.anr.av { *; }
-keepnames class * extends com.google.android.libraries.navigation.internal.anr.ba
