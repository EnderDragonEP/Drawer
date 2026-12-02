# Third-party notices

Drawer is built on the open-source components below. The released APK contains all of them; the Android libraries only in part, as the build leaves out the code that is not used.

## Main components

| Component | Version | License | Source |
| --- | --- | --- | --- |
| [Flutter](https://flutter.dev) framework and engine | 3.47.8 | BSD-3-Clause | <https://github.com/flutter/flutter> |
| [Dart](https://dart.dev) runtime and core libraries (via Flutter) | 3.13.7 | BSD-3-Clause | <https://github.com/dart-lang/sdk> |
| [liquid_glass_widgets](https://pub.dev/packages/liquid_glass_widgets), with its shaders | 1.24.0 | MIT | <https://github.com/sdegenaar/liquid_glass_widgets> |
| [Cupertino Icons](https://pub.dev/packages/cupertino_icons) font | 2.0.0 | MIT | <https://github.com/flutter/packages/tree/main/third_party/packages/cupertino_icons> |
| [Material Icons](https://fonts.google.com/icons) font (via Flutter) | as in Flutter 3.47.8 | CC-BY-4.0 as shipped with Flutter; Apache-2.0 from Google | see [below](#icon-fonts) |
| [Kotlin](https://kotlinlang.org) standard library | 2.4.0 | Apache-2.0 | <https://github.com/JetBrains/kotlin> |

## Supporting packages

Dart packages that Flutter itself, and its support for other languages (`flutter_localizations`, a part of Flutter), depend on:

| Package | Version | License | Source |
| --- | --- | --- | --- |
| characters | 1.4.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/characters> |
| clock | 1.1.3 | Apache-2.0 | <https://github.com/dart-lang/tools/tree/main/pkgs/clock> |
| collection | 1.19.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/collection> |
| intl | 0.20.3 | BSD-3-Clause | <https://github.com/dart-lang/i18n/tree/main/pkgs/intl> |
| material_color_utilities | 0.13.0 | Apache-2.0 | <https://github.com/material-foundation/material-color-utilities/tree/main/dart> |
| meta | 1.18.3 | BSD-3-Clause | <https://github.com/dart-lang/sdk/tree/main/pkg/meta> |
| path | 1.9.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/path> |
| vector_math | 2.4.0 | BSD-3-Clause | <https://github.com/flutter/core-packages/tree/main/packages/vector_math> |

Android libraries that Flutter's Android embedding brings in:

| Library | Version | License | Source |
| --- | --- | --- | --- |
| AndroidX Activity | 1.8.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Annotation, Annotation Experimental | 1.8.1, 1.4.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Arch Core (common, runtime) | 2.2.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Collection | 1.1.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Concurrent Futures | 1.1.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Core, Core KTX | 1.13.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX CustomView | 1.0.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX ExifInterface | 1.4.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Fragment | 1.7.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Interpolator | 1.0.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Lifecycle (common, runtime, process, LiveData, ViewModel, ViewModel SavedState) | 2.7.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Loader | 1.0.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX ProfileInstaller | 1.3.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX SavedState | 1.2.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Startup | 1.1.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Tracing | 1.2.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX VersionedParcelable | 1.1.1 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX ViewPager | 1.0.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| AndroidX Window, Window Java, Window Extensions Core | 1.2.0, 1.2.0, 1.0.0 | Apache-2.0 | <https://github.com/androidx/androidx> |
| Guava ListenableFuture | 1.0 | Apache-2.0 | <https://github.com/google/guava> |
| JetBrains Java Annotations | 23.0.0 | Apache-2.0 | <https://github.com/JetBrains/java-annotations> |
| JSpecify | 1.0.0 | Apache-2.0 | <https://github.com/jspecify/jspecify> |
| kotlinx.coroutines (core, Android) | 1.7.1 | Apache-2.0 | <https://github.com/Kotlin/kotlinx.coroutines> |
| ReLinker | 1.4.5 | Apache-2.0 | <https://github.com/KeepSafe/ReLinker> |

The versions are the ones used to build the APK: those in `pubspec.lock`, and those that Flutter 3.47.8 and its Gradle plugin resolve (`gradlew app:dependencies --configuration releaseRuntimeClasspath` in `android/` lists them).

## The Flutter engine's own components

The engine (`libflutter.so` in the APK) is built from third-party libraries of its own. The best known of them:

| Component | License |
| --- | --- |
| [Skia](https://skia.org) | BSD-3-Clause |
| [ICU](https://icu.unicode.org) | Unicode License |
| [HarfBuzz](https://harfbuzz.github.io) | MIT (the "Old MIT" license) |
| [FreeType](https://freetype.org) | FreeType License (FTL) |
| [libpng](http://www.libpng.org/pub/png/libpng.html) | PNG Reference Library License v2 |
| [libjpeg-turbo](https://libjpeg-turbo.org) | IJG, BSD-3-Clause and zlib |
| [libwebp](https://chromium.googlesource.com/webm/libwebp) | BSD-3-Clause |
| [zlib](https://zlib.net) | Zlib |
| [BoringSSL](https://boringssl.googlesource.com/boringssl) | Apache-2.0 |
| [Abseil](https://abseil.io) | Apache-2.0 |
| [Expat](https://libexpat.github.io) | MIT |
| [FlatBuffers](https://flatbuffers.dev) | Apache-2.0 |
| [Vulkan Memory Allocator](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator) | MIT |
| [Wuffs](https://github.com/google/wuffs) | Apache-2.0 |
| [double-conversion](https://github.com/google/double-conversion) | BSD-3-Clause |
| libc++ and libc++abi ([LLVM](https://llvm.org)) | Apache-2.0 with LLVM exceptions |

Flutter names all of them, with every copyright notice and the full text of every license, in the license file it puts in the app when it is built: `assets/flutter_assets/NOTICES.Z` in the APK (a gzip file of plain text). It covers the framework, the engine and each of its components, and the Dart packages above. The file lists what the engine is built from on every platform, so not all of it is in the Android library.

## liquid_glass_widgets (MIT)

All of Drawer's glass and its controls are drawn by liquid_glass_widgets, Copyright (c) 2024–2026 Sebastian Degenaar, used under the [MIT License](https://pub.dev/packages/liquid_glass_widgets/license). The package includes code derived from two others, both MIT licensed (its `THIRD_PARTY_NOTICES` file has the details):

| Work | Version | Copyright | Source |
| --- | --- | --- | --- |
| liquid_glass_renderer (the rendering engine) | 0.2.0-dev.4 | Copyright 2025 Tim Lehmann for whynotmake.it | <https://github.com/whynotmake-it/flutter_liquid_glass/tree/main/packages/liquid_glass_renderer> |
| motor (spring animation utilities) | 1.1.0 | Copyright (c) 2024 Tim Lehmann for whynotmake.it | <https://github.com/whynotmake-it/rivership/tree/main/packages/motor> |

## Icon fonts

The APK contains two icon fonts, each cut down to the icons Drawer uses.

- **Cupertino Icons** (`CupertinoIcons.ttf`), Copyright (c) 2016 Vladimir Kharlampidi, used under the [MIT License](https://pub.dev/packages/cupertino_icons/license).
- **Material Icons** (`MaterialIcons-Regular.otf`), by Google, as Flutter ships it. Flutter's copy comes with the text of the [Creative Commons Attribution 4.0 International License](https://creativecommons.org/licenses/by/4.0/) (`materialicons_license.txt` in its `material_fonts` artifact); Google publishes the icons at <https://github.com/google/material-design-icons> under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

## Apache-2.0 components

The Kotlin standard library is Copyright JetBrains s.r.o. and Kotlin Programming Language contributors. The AndroidX libraries are Copyright The Android Open Source Project. They and the other Apache-2.0 components above are used under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

## Not included

Drawer shows the icons of the apps and icon packs installed on the phone, and can import a backup made by Smart Launcher. None of these are part of Drawer, and each belongs to its owner. Drawer is not affiliated with Smart Launcher.
