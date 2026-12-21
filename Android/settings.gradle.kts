// SPDX-License-Identifier: GPL-3.0-only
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
    }
}

rootProject.name = "RateCueRemote"

// core     what the protocol says, with no input or output: messages, the state, the session
// link     the connection to the helper: a WebSocket over TLS that accepts one certificate
// standin  a stand-in for the helper, for the tests and for trying the app with no Mac
// app      the Android app: its screens, the phone's protected storage, Bonjour and the camera
include(":core", ":link", ":standin", ":app")
