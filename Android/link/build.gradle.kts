// SPDX-License-Identifier: GPL-3.0-only
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
}

java {
    sourceCompatibility = JavaVersion.VERSION_11
    targetCompatibility = JavaVersion.VERSION_11
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_11)
    }
}

dependencies {
    api(project(":core"))
    implementation(libs.okhttp)
    testImplementation(kotlin("test"))
    testImplementation(project(":standin"))
}

tasks.test {
    useJUnitPlatform()
    // The made-up music that the pictures of the app are taken with.
    systemProperty("ratecue.pictures", rootProject.file("pictures").path)
    inputs.dir(rootProject.file("pictures/covers"))
    inputs.file(rootProject.file("pictures/music.json"))
}
