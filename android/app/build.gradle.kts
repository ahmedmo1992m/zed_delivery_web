plugins
 {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

 



android {
       signingConfigs {
    create("release") {
        storeFile = file("../my-release-key.keystore")
        storePassword = "0145495263"
        keyAlias = "my-key-alias"
        keyPassword = "0145495263"
    }
}

buildTypes {
    getByName("release") {
        isMinifyEnabled = true
        isShrinkResources = true
        signingConfig = signingConfigs.getByName("release")
    }
}

    namespace = "com.zed.delivery"
    compileSdk = 35
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true 


    }

    kotlinOptions {
          jvmTarget = "17"   
           }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.zed.delivery"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 23
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

   
}
dependencies {
  implementation("com.google.android.material:material:1.11.0")
    // تحديث الـ BOM لنسخة أحدث عشان تليق على تحديثات الـ Pub اللي عملناها
    implementation(platform("com.google.firebase:firebase-bom:33.1.2")) 
    
    implementation("com.google.firebase:firebase-messaging") 
    
    // شلنا الـ -ktx خالص وبقت كده:
    implementation("com.google.firebase:firebase-analytics") 
    
    implementation("com.onesignal:OneSignal:[5.0.0, 5.99.99]")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")


}

flutter {
    source = "../.."
}
