# Shrinks the embedded host jar. Input, output and the JDK jmods are passed by build-host.sh.
-dontoptimize
-dontobfuscate
-dontwarn **
-ignorewarnings

-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,RuntimeVisibleAnnotations,Exceptions,Kotlin*

# the host and the API surface extensions reference by name
-keep class oneechan.host.** { *; }
-keep class xyz.nulldev.** { *; }
-keep class kotlin.** { *; }
-keep class kotlinx.coroutines.** { *; }
-keep class kotlinx.serialization.** { *; }
-keep class okhttp3.** { *; }
-keep class okio.** { *; }
-keep class org.jsoup.** { *; }
-keep class rx.** { *; }
-keep class uy.kohesive.injekt.** { *; }
-keep class eu.kanade.tachiyomi.** { *; }
-keep class android.** { *; }
-keep class androidx.** { *; }
-keep class app.cash.quickjs.** { *; }

# loaded by name or through META-INF/services
-keep class org.mozilla.javascript.** { *; }
-keep class kotlin.reflect.jvm.internal.** { *; }
-keep class com.luciad.imageio.webp.** { *; }
-keep class com.twelvemonkeys.imageio.** { *; }
-keep class com.ibm.icu.impl.TimeZoneNamesFactoryImpl { *; }
-keep class com.ibm.icu.impl.ICULangDataTables { *; }
-keep class com.ibm.icu.impl.ICURegionDataTables { *; }
-keep class org.bouncycastle.pqc.jcajce.provider.BouncyCastlePQCProvider { *; }

# configured and loaded by name
-keep class ch.qos.logback.** { *; }
-keep class org.slf4j.** { *; }

-keepclassmembers class * {
    native <methods>;
    *** Companion;
    *** $$serializer;
}
-keep class **$$serializer { *; }
-keepclassmembers class * implements java.io.Serializable { *; }

-adaptresourcefilenames
-adaptresourcefilecontents META-INF/services/**
