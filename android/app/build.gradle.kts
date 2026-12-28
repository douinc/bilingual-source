import java.net.URI
import java.util.Properties
import javax.inject.Inject

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "so.dou.bilingual"
    compileSdk = 36
    ndkVersion = "29.0.14206865"

    defaultConfig {
        applicationId = "so.dou.bilingual"
        minSdk = 28
        targetSdk = 36
        versionCode = System.getenv("ANDROID_VERSION_CODE")?.toInt() ?: 1
        // Share the public version with XcodeGen. Play build codes remain independent.
        versionName = rootProject.file("../project.yml").readLines()
            .single { it.trimStart().startsWith("MARKETING_VERSION:") }
            .substringAfter(':').trim().removeSurrounding("\"")
            .also { require(it.matches(Regex("""[0-9]+(\.[0-9]+){1,2}"""))) }
        ndk {
            // Phones, and the emulator on a desktop.
            abiFilters += listOf("arm64-v8a", "x86_64")
        }
    }

    // Upload key for Play (Play App Signing holds the app signing key).
    // CI passes it in env vars; locally, android/keystore.properties (gitignored)
    // with storeFile/storePassword/keyAlias/keyPassword. Without either, release
    // builds are unsigned.
    val keystoreProps = Properties().apply {
        val file = rootProject.file("keystore.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
    fun signingValue(env: String, prop: String): String? =
        System.getenv(env)?.takeIf { it.isNotEmpty() } ?: keystoreProps.getProperty(prop)
    val uploadStoreFile = signingValue("ANDROID_KEYSTORE_FILE", "storeFile")

    signingConfigs {
        if (uploadStoreFile != null) {
            create("upload") {
                storeFile = file(uploadStoreFile)
                storePassword = signingValue("ANDROID_KEYSTORE_PASSWORD", "storePassword")
                keyAlias = signingValue("ANDROID_KEY_ALIAS", "keyAlias") ?: "upload"
                keyPassword = signingValue("ANDROID_KEY_PASSWORD", "keyPassword")
                    ?: signingValue("ANDROID_KEYSTORE_PASSWORD", "storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfigs.findByName("upload")?.let { signingConfig = it }
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

// sherpa-onnx is published as a release file only, not on a Maven repository: it is fetched
// once into app/libs, which is not checked in.
val sherpaVersion = "2.0.4"
val sherpaAar = layout.projectDirectory.file("libs/sherpa-onnx-$sherpaVersion.aar")
val fetchSherpa by tasks.registering {
    outputs.file(sherpaAar)
    onlyIf { !sherpaAar.asFile.exists() }
    doLast {
        val url = "https://github.com/k2-fsa/sherpa-onnx/releases/download/v$sherpaVersion/sherpa-onnx-$sherpaVersion.aar"
        val target = sherpaAar.asFile
        target.parentFile.mkdirs()
        val part = File(target.path + ".part")
        URI(url).toURL().openStream().use { input -> part.outputStream().use { input.copyTo(it) } }
        part.renameTo(target)
    }
}
tasks.named("preBuild") { dependsOn(fetchSherpa) }

// TinyASR, compiled from Vendor/tinyasr with Rust and joined to Kotlin by src/main/cpp.
abstract class BuildTinyasr @Inject constructor(private val exec: ExecOperations) : DefaultTask() {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val sources: ConfigurableFileCollection
    @get:InputFile @get:PathSensitive(PathSensitivity.NONE) abstract val script: RegularFileProperty
    @get:Input abstract val ndk: Property<String>
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction
    fun build() {
        exec.exec { commandLine(script.get().asFile.path, "android", ndk.get(), output.get().asFile.path) }
    }
}
val buildTinyasr by tasks.registering(BuildTinyasr::class) {
    sources.from("src/main/cpp", "../../Vendor/tinyasr")
    script = file("../../scripts/build-tinyasr.sh")
    ndk = android.sdkDirectory.resolve("ndk/${android.ndkVersion}").path
    output = layout.buildDirectory.dir("tinyasr/jniLibs")
}
androidComponents.onVariants { it.sources.jniLibs?.addGeneratedSourceDirectory(buildTinyasr, BuildTinyasr::output) }

dependencies {
    implementation(project(":core"))
    implementation(files(sherpaAar))

    implementation(platform("androidx.compose:compose-bom:2025.04.01"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.core:core:1.13.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.14.1")
}

// Robolectric downloads the Android it runs the tests on from Maven Central; where that is
// slow or refuses, `-ProbolectricRepo=<url>` points it at a mirror.
tasks.withType<Test>().configureEach {
    // TinyAsrTest needs the library for this computer and the models: scripts/test-tinyasr.sh android.
    (findProperty("tinyasrModels") as String?)?.let {
        systemProperty("tinyasr.models", it)
        systemProperty("java.library.path", findProperty("tinyasrLib") as String)
    }
    (findProperty("robolectricRepo") as String?)?.let { systemProperty("robolectric.dependency.repo.url", it) }
}
