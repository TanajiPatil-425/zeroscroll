plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.zeroscroll.android"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.zeroscroll.android"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    sourceSets.getByName("main").assets.srcDir(
        layout.buildDirectory.dir("generated/zeroscrollAssets")
    )
}

val copyZeroScrollFilters by tasks.registering(Copy::class) {
    from(rootProject.projectDir.parentFile.resolve("ZeroScroll/Filters")) {
        include("youtube.js", "instagram.js")
    }
    into(layout.buildDirectory.dir("generated/zeroscrollAssets"))
}

tasks.named("preBuild").configure {
    dependsOn(copyZeroScrollFilters)
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation(platform("androidx.compose:compose-bom:2025.03.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
}
