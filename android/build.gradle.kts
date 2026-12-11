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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// lint vital crashes on JDK-mismatched detectors (NoSuchMethodError in
// CommentDetector against library sources); not needed for this release.
subprojects {
    tasks.configureEach {
        if (name.startsWith("lintVital")) {
            enabled = false
        }
    }
}

// JVM-target alignment: tflite_flutter 0.12.1 pins Java 11 in its own
// build script but leaves Kotlin's jvmTarget unset, so its Kotlin tasks
// target 17 while its javac tasks target 11 and AGP fails the build with
// "Inconsistent JVM Target Compatibility". Aligning every subproject's
// Java compatibility to the 17 toolchain (what the app and Kotlin already
// use) resolves it in SOURCE, reproducibly, without patching the pub
// cache. This hooks gradle.afterProject (not project.afterEvaluate):
// the subprojects/evaluationDependsOn block below force-evaluates :app
// during root configuration, so project-level afterEvaluate registration
// comes too late and throws "already evaluated".
gradle.afterProject {
    // Task-level AND extension-level: AGP 8 wires the JavaCompile tasks'
    // compatibility from its compileOptions extension lazily, so the
    // extension value must change too. LibraryExtension is not on the
    // root script classpath, hence reflection; scoped to the one plugin
    // that needs it.
    tasks.withType(JavaCompile::class.java).configureEach {
        sourceCompatibility = "17"
        targetCompatibility = "17"
    }
    if (name == "tflite_flutter") {
        val androidExt = extensions.findByName("android") ?: return@afterProject
        val compileOptions = androidExt.javaClass
            .getMethod("getCompileOptions").invoke(androidExt)
        for (setter in listOf("setSourceCompatibility", "setTargetCompatibility")) {
            compileOptions.javaClass
                .getMethod(setter, JavaVersion::class.java)
                .invoke(compileOptions, JavaVersion.VERSION_17)
        }
    }
}
