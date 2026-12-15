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

// flutter_webrtc 0.14.2 hardcodes compileSdk 31, but its androidx dependencies require compiling against
// API 34+. Force the plugin module's compileSdk up so the release AAR-metadata check passes. Reflection keeps
// this working across Android Gradle Plugin versions (the setter name differs between AGP 8 and 9).
subprojects {
    if (name == "flutter_webrtc") {
        afterEvaluate {
            val ext = extensions.findByName("android") ?: return@afterEvaluate
            val attempts = listOf<() -> Unit>(
                { ext.javaClass.getMethod("setCompileSdk", Integer::class.java).invoke(ext, 34) },
                { ext.javaClass.getMethod("compileSdkVersion", Int::class.javaPrimitiveType).invoke(ext, 34) },
                { ext.javaClass.getMethod("compileSdkVersion", String::class.java).invoke(ext, "android-34") },
            )
            attempts.any { runCatching { it() }.isSuccess }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
