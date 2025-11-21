// File: android/build.gradle.kts

import org.gradle.api.file.Directory

plugins {
    // ⭐ FIX/UPDATE: Use a recent stable version for the Google Services plugin
    id("com.google.gms.google-services") version "4.4.4" apply false // Updated from 4.4.1 
    
    // You might also have this line for the Android Gradle Plugin (AGP)
    // id("com.android.application") version "8.5.0" apply false
    // id("org.jetbrains.kotlin.android") version "1.9.22" apply false
}


allprojects {
    repositories {
        google() // CRITICAL for resolving Google and Firebase dependencies
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}