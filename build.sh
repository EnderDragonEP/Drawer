#!/data/data/com.termux/files/usr/bin/bash
# Builds the Drawer APK on this phone.
#
#   ./build.sh            build the release APK
#   ./build.sh --test     run the tests first; stop if one fails
#   ./build.sh --install  open Android's installer on the new APK afterwards
#
# Uses the Flutter/Android toolchain that ~/build.sh sets up (run `~/build.sh --setup`
# once if it is missing). The APK is copied to /sdcard/Download/Drawer.apk.
set -euo pipefail
cd "$(dirname "$0")"

export JAVA_HOME="$PREFIX/lib/jvm/java-21-openjdk"
export ANDROID_HOME="$HOME/android-sdk"
export PATH="$HOME/flutter/bin:$PATH"
unset LD_PRELOAD # Termux's exec helper breaks Flutter's glibc programs

run_tests=0 install=0
for arg in "$@"; do
  case "$arg" in
    --test) run_tests=1 ;;
    --install) install=1 ;;
    *) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
  esac
done

flutter pub get
if [ $run_tests -eq 1 ]; then flutter test; fi
flutter build apk --release --target-platform android-arm64

apk=build/app/outputs/flutter-apk/app-release.apk
echo "Built $apk ($(du -h "$apk" | cut -f1))"
if cp "$apk" /sdcard/Download/Drawer.apk 2> /dev/null; then
  echo "Copied to /sdcard/Download/Drawer.apk"
fi
if [ $install -eq 1 ]; then termux-open --view "$apk"; fi
