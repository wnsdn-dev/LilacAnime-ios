pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = "LilacAnime"
include(":shared")
// The Android port of the iOS app (docs/android-port.md).
if (providers.gradleProperty("includeAndroid").orNull == "true") include(":androidApp", ":androidWhisper")
