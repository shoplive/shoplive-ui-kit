plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    id("maven-publish")
}

val kitVersion = "1.0.0"
val shopliveSdkVersion = "3.0.8"

android {
    namespace = "cloud.shoplive.uikit"
    compileSdk = 36
    defaultConfig { minSdk = 23 }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    publishing { singleVariant("release") { withSourcesJar() } }
}

dependencies {
    api("cloud.shoplive:shoplive-player-sdk:$shopliveSdkVersion")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("androidx.recyclerview:recyclerview:1.3.2")
    api("androidx.viewpager2:viewpager2:1.1.0")
    implementation("androidx.swiperefreshlayout:swiperefreshlayout:1.1.0")
}

publishing {
    publications {
        register<MavenPublication>("release") {
            groupId = "cloud.shoplive"
            artifactId = "shoplive-ui-kit"
            version = kitVersion
            afterEvaluate { from(components["release"]) }
            pom {
                name.set("Shoplive UI Kit")
                description.set("Template UI classes for the Shoplive SDK")
                url.set("https://github.com/shoplive/shoplive-ui-kit")
                licenses {
                    license {
                        name.set("MIT License")
                        url.set("https://github.com/shoplive/shoplive-ui-kit/blob/main/LICENSE")
                    }
                }
                scm { url.set("https://github.com/shoplive/shoplive-ui-kit") }
            }
        }
    }
    repositories {
        // ./gradlew :shoplive-ui-kit:publishReleasePublicationToRepoRepository
        // Output is a Maven-layout directory for the `maven-repo` branch.
        maven {
            name = "repo"
            url = uri(rootProject.layout.buildDirectory.dir("maven-repo"))
        }
    }
}
