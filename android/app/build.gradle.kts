import java.util.Properties
import java.nio.file.Files

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")

// Dedicated public read-only QA lane. Production signing remains the default.
// The QA override is refused when any signing material is present in scope.
val qaUnsignedRelease = System.getenv("MONITOR_QA_UNSIGNED_RELEASE") == "1"
if (qaUnsignedRelease) {
    val signerVariables = listOf(
        "ANDROID_KEYSTORE_BASE64", "ANDROID_KEYSTORE_PASSWORD", "ANDROID_KEY_ALIAS",
        "ANDROID_KEY_PASSWORD", "ANDROID_KEYSTORE_PATH", "ANDROID_KEYSTORE",
        "CM_KEYSTORE_PATH", "CM_KEYSTORE_PASSWORD", "CM_KEY_ALIAS", "CM_KEY_PASSWORD",
        "MONITOR_UPDATE_PRIVATE_KEY_PEM", "STORE_PASSWORD", "KEY_ALIAS",
        "KEY_PASSWORD", "KEYSTORE_PASSWORD", "KEYSTORE_PATH"
    )
    val repositoryRoot = rootProject.projectDir.parentFile
    val keyFilePresent = repositoryRoot.walkTopDown()
        .onEnter { it.name != ".git" && !Files.isSymbolicLink(it.toPath()) }
        .any {
            val name = it.name.lowercase()
            it.isFile && (
                name in setOf("key.properties", "keystore.properties", "id_rsa", "id_ed25519") ||
                    name.endsWith(".jks") || name.endsWith(".keystore") ||
                    name.endsWith(".p12") || name.endsWith(".pfx") ||
                    name.endsWith(".pkcs12") || name.endsWith(".pem") ||
                    name.endsWith(".key")
            )
        }
    if (signerVariables.any { System.getenv(it) != null } ||
        keystorePropertiesFile.exists() || keyFilePresent
    ) {
        throw GradleException("Unsigned QA must not receive signing material")
    }
}

if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use {
        keystoreProperties.load(it)
    }
}

// Prefer exact environment values in GitHub Actions and Codemagic.
// This avoids Java .properties encoding/escaping changing password characters.
val androidKeystorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
val androidKeyAlias = System.getenv("ANDROID_KEY_ALIAS")
val androidKeyPassword = System.getenv("ANDROID_KEY_PASSWORD")
val cmKeystorePath = System.getenv("CM_KEYSTORE_PATH")
val cmKeystorePassword = System.getenv("CM_KEYSTORE_PASSWORD")
val cmKeyAlias = System.getenv("CM_KEY_ALIAS")
val cmKeyPassword = System.getenv("CM_KEY_PASSWORD")
val monitorUpdatePublicKeyBase64 = System.getenv("MONITOR_UPDATE_PUBLIC_KEY_BASE64")?.trim().orEmpty()
if (monitorUpdatePublicKeyBase64.isNotEmpty() && !Regex("^[A-Za-z0-9+/=]+$").matches(monitorUpdatePublicKeyBase64)) {
    throw GradleException("MONITOR_UPDATE_PUBLIC_KEY_BASE64 contains invalid characters")
}

android {
    namespace = "com.example.abrj_iraq"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.abrj_iraq"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("String", "MONITOR_UPDATE_PUBLIC_KEY_BASE64", "\"$monitorUpdatePublicKeyBase64\"")
    }

    signingConfigs {
        create("release") {
            storeFile = if (!cmKeystorePath.isNullOrBlank()) {
                file(cmKeystorePath)
            } else {
                file(keystoreProperties.getProperty("storeFile", "MISSING_RELEASE_KEYSTORE.jks"))
            }
            storePassword = androidKeystorePassword
                ?: cmKeystorePassword
                ?: keystoreProperties.getProperty("storePassword", "")
            keyAlias = androidKeyAlias
                ?: cmKeyAlias
                ?: keystoreProperties.getProperty("keyAlias", "")
            keyPassword = androidKeyPassword
                ?: cmKeyPassword
                ?: keystoreProperties.getProperty("keyPassword", "")
        }
    }

    buildTypes {
        release {
            signingConfig = if (qaUnsignedRelease) null else signingConfigs.getByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.work:work-runtime:2.11.2")
    implementation("org.bouncycastle:bcprov-jdk18on:1.87")
}
