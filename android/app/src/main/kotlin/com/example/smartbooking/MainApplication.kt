package com.example.smartbooking

import android.app.Application
import com.google.firebase.FirebaseApp

class MainApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // Initialize Firebase as early as possible to avoid logs before configuration
        try {
            FirebaseApp.initializeApp(this)
        } catch (e: Exception) {
            // Fail silently—app will still attempt plugin initialization later
            e.printStackTrace()
        }
    }
}
