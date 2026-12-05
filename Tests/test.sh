#!/bin/zsh
# Runs every YummyOrange test: builds the debug binary, then the original-features regression (Tests/regress-core.sh),
# the new-features run (Tests/features.sh) and every module's --selftest, then the regressions and the media suites
# again with YummyOrange's own LGPL ffmpeg (the one a Mac without ffmpeg downloads) instead of this Mac's. Prints one
# line per suite and exits 1 if anything failed. Takes about ten to fifteen minutes. Outputs go to a new temporary
# folder outside the project (printed at the end): the project sits in iCloud Desktop, whose file provider puts deleted
# files back as "name 2", which broke the output-count checks when they ran inside .build/test-run.
# DW_TEST_BIN=<debug binary> tests that binary instead of building one here (a build kept outside the project).
# DW_TEST_FFMPEG=<absolute ffmpeg path> uses that helper for both passes. It must match the test binary's architecture.
set -u
setopt pipefail
cd "${0:A:h:h}"
if [[ -n "${DW_TEST_BIN:-}" ]]; then
  BIN="$DW_TEST_BIN"
  echo "Testing $BIN"
else
  echo "Building…"
  swift build 2>&1 | grep -E "error|Build complete" || { echo "build failed"; exit 1; }
  # The SwiftPM product keeps its internal name, DropWheel (the app bundle calls its executable YummyOrange).
  BIN="$PWD/.build/debug/DropWheel"
fi
binary_archs=$(lipo -archs "$BIN") || exit 1
host_arch=$(uname -m)
if [[ " $binary_archs " == *" $host_arch "* ]]; then
  test_arch=$host_arch
elif [[ "$binary_archs" == x86_64 ]]; then
  test_arch=x86_64
else
  echo "FAIL test binary: $BIN ($binary_archs) is incompatible with $host_arch"
  exit 1
fi
echo "Test architecture: $test_arch ($BIN)"
if [[ -n "${DW_TEST_FFMPEG:-}" ]]; then
  if [[ "$DW_TEST_FFMPEG" != /* || ! -x "$DW_TEST_FFMPEG" ]]; then
    echo "FAIL helper ffmpeg: DW_TEST_FFMPEG must be an absolute path to an executable"
    exit 1
  fi
  helper_archs=$(lipo -archs "$DW_TEST_FFMPEG") || exit 1
  if [[ " $helper_archs " != *" $test_arch "* ]]; then
    echo "FAIL helper ffmpeg: $DW_TEST_FFMPEG ($helper_archs) lacks $test_arch"
    exit 1
  fi
  echo "Explicit helper ffmpeg: $DW_TEST_FFMPEG ($helper_archs)"
elif [[ "$test_arch" != arm64 ]]; then
  echo "FAIL helper ffmpeg: $test_arch tests require DW_TEST_FFMPEG; the pinned download is arm64"
  exit 1
fi
failed=0

# selftest <suite> <label suffix> [NAME=value…]: one module's --selftest, with those environment variables.
selftest() {
  local t=$1 tag=$2 out st line; shift 2
  out=$(env "$@" "$BIN" --selftest $t 2>/dev/null)
  st=$?
  line=$(print -r -- "$out" | grep -m1 -E "^(PASS|OK|FAIL)")
  if [[ $st -ne 0 || "$line" == FAIL* || -z "$line" ]]; then
    failed=1
    echo "FAIL selftest $t$tag"
    print -r -- "$out" | grep -E "✗|FAIL" | head -5 | sed 's/^/    /'
  else
    echo "ok   selftest $t$tag: ${line#* }"
  fi
}

# Self-tests keep their preferences in memory (SelfTestDefaults). A real UserDefaults suite leaves
# ~/Library/Preferences/<suite>.plist behind for good, so the run fails if any more of those appear.
leftovers() { ls "$HOME/Library/Preferences" 2>/dev/null \
  | grep -cE '^(DropWheel|YummyOrange)\.selftest\.[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\.plist$' }
leftovers_before=$(leftovers)

RUN=$(mktemp -d "${TMPDIR:-/tmp}/yummyorange-test.XXXXXX")
DW_WORK="$RUN/core" zsh Tests/regress-core.sh "$BIN" | head -12 || failed=1
DW_WORK="$RUN/features" zsh Tests/features.sh "$BIN" | tail -12 || failed=1

for t in appshell gesture settings wheel mainthread holdkey image-extras image-extras-files raw-types image-editors \
         image-crop-redact pdf-extras more-formats media-probe archives subtitles target-size textdocs-roundtrip textdocs-encodings \
         textdocs-thread textdocs-limits pdf-text-convert markdown ebooks ebooks-hardening epub-roundtrip pages-synthetic snappy \
         epub-pdf-background presentations spreadsheets shelf results-shelf welcome media-trim media-tools media-split media-merge media-frame pdf-edit pdf-edit-ui \
         clothesline clothesline-hanging clothesline-screenshots menubar menu-latency updater helper links phone-sync; do
  selftest $t ""
done

# The native default also checks the pinned LGPL ARM64 download. An explicit helper bypasses that
# download and remains in effect for the targeted helper suites through the DEBUG lookup.
ours=()
if [[ -n "${DW_TEST_FFMPEG:-}" ]]; then
  ours=(DW_HELPER_HIDE_USER_FFMPEG=1 "DW_TEST_FFMPEG=$DW_TEST_FFMPEG")
else
  pin() { sed -nE "s/^ *$1: \"([^\"]+)\",?\)?\$/\\1/p" Sources/DropWheel/FFmpegHelper.swift | head -1 }
  helper_zip="Website/public/downloads/helpers/$(pin fileName)"
  if [[ ! -f "$helper_zip" || "$(shasum -a 256 "$helper_zip" 2>/dev/null | awk '{print $1}')" != "$(pin sha256)" ]]; then
    echo "FAIL helper ffmpeg: $helper_zip is missing or isn't the pinned build (FFmpegHelper.pinnedBuild's SHA-256)"
    failed=1
  else
    H="$RUN/helper/Helpers"
    mkdir -p "$RUN/helper/unzip" "$H"
    if ditto -x -k --noqtn "$helper_zip" "$RUN/helper/unzip" && mv "$RUN/helper/unzip/"*(/[1]) "$H/ffmpeg-$(pin version)"; then
      echo "Pinned helper ffmpeg: $H/ffmpeg-$(pin version)/ffmpeg ($(lipo -archs "$H/ffmpeg-$(pin version)/ffmpeg"))"
      ours=(DW_HELPER_HIDE_USER_FFMPEG=1 "DW_HELPER_ROOT=$H")
    else
      echo "FAIL helper ffmpeg: could not stage $helper_zip"
      failed=1
    fi
  fi
fi

if (( ${#ours[@]} )); then
  if [[ -z "${DW_TEST_FFMPEG:-}" ]]; then
    env "${ours[@]}" DW_WORK="$RUN/core-helper" zsh Tests/regress-core.sh "$BIN" | head -12 | sed 's/^/[helper ffmpeg] /' || failed=1
    env "${ours[@]}" DW_WORK="$RUN/features-helper" zsh Tests/features.sh "$BIN" | tail -12 | sed 's/^/[helper ffmpeg] /' || failed=1
  fi
  for t in more-formats media-probe target-size media-trim media-tools media-split media-merge media-frame; do
    selftest $t " (helper ffmpeg)" "${ours[@]}"
  done
fi

sleep 3   # cfprefsd writes a suite's file a moment after the process that used it ends
leftovers_after=$(leftovers)
if (( leftovers_after > leftovers_before )); then
  failed=1
  echo "FAIL self-test preferences: $(( leftovers_after - leftovers_before )) new *.selftest.<UUID>.plist in ~/Library/Preferences"
else
  echo "ok   self-test preferences: none left in ~/Library/Preferences ($leftovers_after there)"
fi

if [[ $failed -eq 0 ]]; then echo "All tests passed."; else echo "Some tests failed. Outputs: $RUN"; fi
exit $failed
