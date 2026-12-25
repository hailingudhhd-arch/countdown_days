allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// On Windows, Flutter's native shader/AOT compilers cannot read a
// non-ASCII path. Gradle canonicalizes projectDir, which discards a junction
// used by the outer Flutter command. Preserve an optional tool-path alias
// for compiler output as well; it points to the same desktop source/files.
// With no override, every platform retains the existing build directory.
val compilerSourceAlias = providers.environmentVariable("COUNTDOWN_FLUTTER_SOURCE").orNull
val newBuildDir: Directory =
    if (compilerSourceAlias.isNullOrBlank()) {
        rootProject.layout.buildDirectory.dir("../../build").get()
    } else {
        rootProject.layout.projectDirectory.dir("$compilerSourceAlias/build")
    }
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
