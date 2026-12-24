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
        versionCode = 1
        versionName = "0.1.0"
        buildConfigField("String", "COMMIT", "\"$commit\"")
        buildConfigField("boolean", "COMMIT_CHANGED", changedSince.toString())
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    buildFeatures {
        buildConfig = true
    }

    testOptions {
        unitTests.all { it.useJUnitPlatform() }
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
