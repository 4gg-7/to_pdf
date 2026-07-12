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

// MEMAKSA SEMUA PLUGIN (seperti share_plus) MENGGUNAKAN SDK 35
subprojects {
    afterEvaluate {
        if (project.hasProperty("android")) {
            val android = project.extensions.findByName("android")
            // Menggunakan refleksi untuk mengatur compileSdkVersion agar tidak terjadi error tipe data
            try {
                val method = android?.javaClass?.getMethod("compileSdkVersion", Int::class.javaPrimitiveType ?: Integer.TYPE)
                method?.invoke(android, 35)
            } catch (e: Exception) {
                // Mencoba alternatif jika metode di atas gagal
                try {
                    val method = android?.javaClass?.getMethod("setCompileSdkVersion", Int::class.javaPrimitiveType ?: Integer.TYPE)
                    method?.invoke(android, 35)
                } catch (e2: Exception) {}
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
