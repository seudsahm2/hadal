# Picked up automatically by the Flutter Gradle plugin for release builds.
#
# Fix for the startup crash "Failed to create an instance of
# androidx.work.impl.WorkDatabase": WorkManager (pulled in by the ads/Firebase
# SDKs) builds its Room database by reflection via the generated *_Impl class's
# no-arg constructor. AGP 9's R8 full mode strips constructors that are only
# reached by reflection, so keep them explicitly.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }

# Keep generic signatures / annotations used by reflective SDK code.
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod
