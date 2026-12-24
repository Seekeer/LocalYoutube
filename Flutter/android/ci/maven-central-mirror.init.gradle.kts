// CI only: the GitHub workflows copy this file to ~/.gradle/init.d.
//
// GitHub-hosted runners share outgoing addresses, and Maven Central answers them
// with "429 Too Many Requests" when the address exceeds its limit. Every CI build
// starts with an empty Gradle cache, so a single 429 fails it. Google's public copy
// of Maven Central is asked first; Central itself stays as the fallback for
// artifacts the copy does not have.
//
// An init script is required: Flutter's included build (flutter_tools/gradle)
// resolves its plugins through plugins.gradle.org, which redirects to Central, and
// the repositories in this project's settings.gradle.kts do not apply to it.

fun RepositoryHandler.mavenCentralMirror() {
    maven {
        name = "MavenCentralMirror"
        url = uri("https://maven-central.storage-download.googleapis.com/maven2/")
    }
}

beforeSettings {
    pluginManagement.repositories {
        mavenCentralMirror()
        // Declaring any repository here drops the implicit plugin portal.
        google()
        gradlePluginPortal()
    }
    dependencyResolutionManagement.repositories {
        mavenCentralMirror()
    }
}

// Runs before the root build script, whose allprojects block adds Central.
allprojects {
    buildscript.repositories.mavenCentralMirror()
    // Flutter's included build forbids repositories declared by projects.
    if (gradle.parent == null) {
        repositories.mavenCentralMirror()
    }
}
