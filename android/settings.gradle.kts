pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        // Shoplive SDK
        maven { url = uri("https://sdk.shoplive.cloud/maven-repo") }
    }
}
rootProject.name = "shoplive-ui-kit-android"
include(":shoplive-ui-kit")
include(":sample")
