plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "cloud.shoplive.uikit.sample"
    compileSdk = 36
    defaultConfig {
        applicationId = "cloud.shoplive.uikit.sample"
        minSdk = 23
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    implementation(project(":shoplive-ui-kit"))
    implementation("androidx.appcompat:appcompat:1.7.0")
}
