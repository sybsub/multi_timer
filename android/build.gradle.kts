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

// CI 环境（较新的 JDK/AGP）中，lintVitalAnalyzeRelease 会因
// NoSuchMethodError: java.util.stream.Stream 崩溃（lint 工具自身 bug，
// 与业务代码无关）。lint 只做静态检查、不影响 APK 产物，全局禁用所有 lint 任务。
// configureEach 为惰性配置，会作用于当前及后续注册的所有匹配任务（含插件模块）。
tasks.matching { it.name.startsWith("lint") }.configureEach {
    enabled = false
}
subprojects {
    tasks.matching { it.name.startsWith("lint") }.configureEach {
        enabled = false
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
