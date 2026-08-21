plugins {
    alias(libs.plugins.android.application)
}

android {
    namespace = "yunbierdika.tyrano2android"
    compileSdk = 34

    defaultConfig {
        applicationId = "game.devilconnection"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    signingConfigs {
        create("release") {
            // 从 gradle.properties 读取(默认与 setup.sh 生成的密钥一致),可自行覆盖
            val ksFile = (project.findProperty("keystoreFile") as String?) ?: "../devilconnection.keystore"
            val ksPass = (project.findProperty("keystorePassword") as String?) ?: "devilconnection123"
            val ksAlias = (project.findProperty("keystoreAlias") as String?) ?: "devilconnection"
            val ksKeyPass = (project.findProperty("keystoreKeyPassword") as String?) ?: ksPass
            storeFile = file(ksFile)
            storePassword = ksPass
            keyAlias = ksAlias
            keyPassword = ksKeyPass
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            // 资源收缩会触发 aapt2 optimize 步骤，旧版 aapt2 下该步骤输出为空，故关闭
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.getByName("release")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }
}

dependencies {
    implementation(libs.androidx.activity.ktx)
    implementation(libs.androidx.webkit)
    implementation(libs.androidx.documentfile)
}