// File: android/app/build.gradle.kts

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    
    // ⭐ CORRECT: Google Services Plugin applied here
    id("com.google.gms.google-services")
}

android {
    namespace = "com.example.smartbooking"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.smartbooking"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// ⭐ THE DEPENDENCY FIX IS HERE ⭐
dependencies {
    // Import the Firebase BoM (Bill of Materials) FIRST
    // This manages all your Firebase library versions for consistency.
    // NOTE: Check the Firebase documentation for the very latest version.
    implementation(platform("com.google.firebase:firebase-bom:34.6.0")) 

    // ✅ KEY FIX: The 'firebase-core' dependency that was causing the error
    // (e.g., 'com.google.firebase:firebase-core:') is REMOVED.
    // The Flutter 'firebase_core' plugin will add this dependency correctly.

    // TODO: Add the dependencies for other Firebase products you want to use (e.g., Auth, Firestore)
    // IMPORTANT: When using BoM, DO NOT include a version number here.
    // Example for Firestore:
    // implementation("com.google.firebase:firebase-firestore-ktx") 
    // Example for Authentication:
    // implementation("com.google.firebase:firebase-auth-ktx") 
}

flutter {
    source = "../.."
}