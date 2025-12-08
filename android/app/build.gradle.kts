plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // This plugin is required for Firebase to work
    id("com.google.gms.google-services")
}

android {
    // TODO: Verify this matches your package name in AndroidManifest.xml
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
        // TODO: Specify your own unique Application ID
        applicationId = "com.example.smartbooking"
        
        // Ensure this is at least 21 for Firebase
        minSdk = flutter.minSdkVersion 
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        
        // Use this if your app has a lot of methods/dependencies
        multiDexEnabled = true 
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    // ⭐ THE FIX: Import the Firebase Bill of Materials (BoM)
    // This tells Gradle which versions of the Firebase libraries to use.
    implementation(platform("com.google.firebase:firebase-bom:33.7.0"))

    // Now you can declare these WITHOUT version numbers
    implementation("com.google.firebase:firebase-firestore-ktx")
    implementation("com.google.firebase:firebase-auth-ktx")
    implementation("com.google.firebase:firebase-storage-ktx")
}
