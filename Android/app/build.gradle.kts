// SPDX-License-Identifier: GPL-3.0-only
plugins {
    alias(libs.plugins.android.application)
}

/** What git says in this folder, or nothing where git or a clone is not to be had. */
fun git(vararg words: String): String = runCatching {
    providers.exec {
        workingDir = rootDir
        commandLine("git", *words)
        isIgnoreExitValue = true
    }.standardOutput.asText.get().trim()
}.getOrDefault("")

// The commit the app is built from, for Settings and for the log, as the helper says its own. It
// is empty outside a clone. The second says whether files under this folder differ from it, so
// that a build of work not yet committed does not pass for the commit before it.
val commit = git("rev-parse", "--short=7", "HEAD")
val changedSince = commit.isNotEmpty() && git("status", "--porcelain", "--", ".").isNotEmpty()

// The key a released app is signed with is kept outside the repository. Where it is and its words
// come from Gradle's properties, and the file for them is the one in the user's own Gradle folder.
// Without them a release build is made unsigned, as every one was before Dec 25, 2026.
fun releaseKey(name: String): String? = providers.gradleProperty("ratecueRemote.release.$name").orNull
val releaseStore = releaseKey("storeFile")

android {
    namespace = "org.ratecue.remote"
    // OkHttp's Android library asks for 37 to compile against. What the app does on a phone is
    // set by targetSdk, below.
    compileSdk = 37

    defaultConfig {
        applicationId = "org.ratecue.remote"
        // Android 6.0: the oldest version whose key store keeps the handset's token, and the one
        // the HTC One A9 came with.
        minSdk = 23
        // Not 37 yet: an app that targets Android 17 has to ask for leave to use the home
        // network, and this one does not ask yet.
        targetSdk = 36
        versionCode = 18
        versionName = "0.4.1"
        buildConfigField("String", "COMMIT", "\"$commit\"")
        buildConfigField("boolean", "COMMIT_CHANGED", changedSince.toString())
    }

    signingConfigs {
        if (releaseStore != null) {
            create("release") {
                storeFile = file(releaseStore)
                storePassword = releaseKey("storePassword")
                keyAlias = releaseKey("keyAlias")
                keyPassword = releaseKey("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Nothing is shrunk and nothing renamed: the app is small, and what a phone runs is
            // what the source says.
            signingConfig = signingConfigs.findByName("release")
        }
    }

    // The app carries no list of its libraries in a form that only Google reads. NOTICE has them.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    buildFeatures {
        buildConfig = true
    }

    testOptions {
        unitTests.all {
            it.useJUnitPlatform()
            // The tests read the layouts, the sizes, the words and the colors, and the front page
            // for the part that the first screen opens. Without this Gradle would not run them
            // again where one of those alone has changed.
            it.inputs.dir("src/main/res")
            it.inputs.file(rootProject.file("../README.md"))
        }
    }

    lint {
        // The app is installed from a file and is in English only. Why it targets 36 is said
        // above.
        disable += setOf("MissingTranslation", "GoogleAppIndexingWarning", "OldTargetApi")
        abortOnError = true
    }
}

dependencies {
    implementation(project(":link"))
    // To read the pairing's QR code.
    implementation(libs.zxing.core)
    testImplementation(kotlin("test"))
    // Named here because the Android plugin does not choose a test framework by itself.
    testImplementation(kotlin("test-junit5"))
}
