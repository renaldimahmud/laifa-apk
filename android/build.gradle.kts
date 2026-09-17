allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Otomatis naikkan compileSdk ke 35 khusus untuk plugin lawas (Agora SDK 31)
subprojects {
    afterEvaluate {
        if (project.hasProperty("android")) {
            val android = project.extensions.findByName("android")
            if (android is com.android.build.gradle.BaseExtension) {
                val sdkStr = android.compileSdkVersion ?: ""
                val sdkNum = sdkStr.filter { it.isDigit() }.toIntOrNull() ?: 0
                if (project.name.contains("agora") || (sdkNum in 1..33)) {
                    android.compileSdkVersion(35)
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

plugins {
    id("com.android.application") apply false
    id("com.android.library") apply false
    id("kotlin-android") apply false
    id("com.google.gms.google-services") version "4.4.2" apply false
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
