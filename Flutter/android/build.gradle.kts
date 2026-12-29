allprojects {
    repositories {
        google()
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

// Plugins that do not name an NDK get the Android Gradle Plugin default, which
// differs from Flutter's: Gradle then installs a second NDK (about 20 s in CI).
// When only one platform is requested, plugins skip native code for the others.
val requestedPlatforms = providers.gradleProperty("target-platform").orNull
subprojects {
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension>("android") {
            (project(":app").extensions.getByName("android") as com.android.build.gradle.BaseExtension)
                .ndkVersion.let { ndkVersion = it }
            if (requestedPlatforms == "android-arm64") {
                defaultConfig.ndk.abiFilters += "arm64-v8a"
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
