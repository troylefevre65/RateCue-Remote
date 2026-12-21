// SPDX-License-Identifier: GPL-3.0-only
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    application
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
    implementation(libs.okhttp.mockwebserver)
    // The stand-in's certificate is part of what it shows the tests.
    api(libs.okhttp.tls)
    implementation(libs.zxing.core)
}

application {
    mainClass.set("org.ratecue.remote.standin.MainKt")
}

// The stand-in is driven from the keyboard.
tasks.named<JavaExec>("run") {
    standardInput = System.`in`
}
