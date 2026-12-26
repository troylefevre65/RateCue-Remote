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
    api(libs.serialization.json)
    testImplementation(kotlin("test"))
}

tasks.test {
    useJUnitPlatform()
    // The example messages the helper's tests read too, and the examples of the rules this app shares with the apps for Apple's devices.
    systemProperty("ratecue.fixtures", rootProject.file("../Protocol/fixtures").path)
    systemProperty("ratecue.rules", rootProject.file("../Protocol/rules").path)
    // Without this Gradle would not run the tests again where an example alone has changed.
    inputs.dir(rootProject.file("../Protocol"))
    // With -PwriteRules the examples are given what the rules give now, and written anew.
    systemProperty("ratecue.rules.write", providers.gradleProperty("writeRules").isPresent)
}
