#!/bin/bash
#
# Runs the BiggerNotesScreenshots tests on each display size that the App Store
# asks for, and collects the results as PNGs that can be uploaded as they are,
# named like "iPad/iPad - Note List.png":
#
#   <output>/iPhone (medium)/         1206 x 2622  (iPhone 18 Pro)
#   <output>/iPhone (large)/          1320 x 2868  (iPhone 18 Pro Max)
#   <output>/iPhone Duo (outer)/      1398 x 2034  (iPhone Duo, closed)
#   <output>/iPhone Duo (inner)/      2853 x 2007  (iPhone Duo, open)
#   <output>/iPad/                    2064 x 2752  (iPad Pro 13-inch)
#
# These are named after the displays in App Store Connect, where each size has its own place
# to upload. App Store Connect scales them for the sizes that aren't here. Sizes are from:
# https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
#
# Usage: scripts/screenshots.sh [output directory]     (default: ./screenshots)
#
# Each run uses new, temporary simulators, so your own are left alone.
# Requires Xcode 27.3 or later, with a simulator runtime that supports iPhone Duo.

set -euo pipefail

# folder | simulator device type | accepted size | hinge position ("-" if none)
#
# The two lanes run at the same time, each on one simulator at a time. More simulators than
# that can overload a laptop. Neighbors in a lane with the same device type share a simulator.
LANE_1=(
    "iPhone Duo (outer)|iPhone Duo|1398x2034|closed"
    "iPhone Duo (inner)|iPhone Duo|2853x2007|open"
)
LANE_2=(
    "iPhone (medium)|iPhone 18 Pro|1206x2622|-"
    "iPhone (large)|iPhone 18 Pro Max|1320x2868|-"
    "iPad|iPad Pro 13-inch (M5)|2064x2752|-"
)

case "${1:-}" in
    -h|--help) sed -n '3,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
esac

output=${1:-screenshots}
mkdir -p "$output"
output=$(cd "$output" && pwd)
cd "$(dirname "$0")/.."

die() { echo "error: $*" >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/biggernotes-screenshots.XXXXXX")
lanes=()

remove_simulator() {
    xcrun simctl shutdown "$1" >/dev/null 2>&1 || true
    xcrun simctl delete "$1" >/dev/null 2>&1 || true
}

cleanup() {
    local status=$? lane simulator
    trap - EXIT INT TERM
    for lane in ${lanes[@]+"${lanes[@]}"}; do
        # Stop the lane before the command it is waiting on, so that it doesn't start another
        kill "$lane" 2>/dev/null || true
        pkill -P "$lane" 2>/dev/null || true
    done
    wait
    if [[ -f "$work/simulators" ]]; then
        while read -r simulator; do remove_simulator "$simulator"; done <"$work/simulators"
    fi
    if [[ $status -eq 0 ]]; then
        rm -rf "${work:?}"
    else
        echo "Failed. Logs and test results are in $work" >&2
    fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# Prints the identifier of the newest installed runtime that supports a device type
newest_runtime() {
    xcrun simctl list runtimes --json | /usr/bin/python3 -c '
import json, sys
runtimes = [r for r in json.load(sys.stdin)["runtimes"]
            if r["isAvailable"] and r.get("platform", "iOS") == "iOS"
            and any(d["name"] == sys.argv[1] for d in r["supportedDeviceTypes"])]
if runtimes:
    print(max(runtimes, key=lambda r: [int(n) for n in r["version"].split(".")])["identifier"])
' "$1"
}

# Copies the screenshots out of an xcresult attachment export, named after the device and screenshot
collect() {
    /usr/bin/python3 - "$1" "$2" "$3" <<'PYTHON'
import json, os, re, shutil, sys
source, destination, device = sys.argv[1:]
with open(os.path.join(source, "manifest.json")) as f:
    tests = json.load(f)
for test in tests:
    for item in test["attachments"]:
        # "Note List_0_<UUID>.png" -> "iPad - Note List.png"
        name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}(?=\.\w+$)", "", item["suggestedHumanReadableName"])
        if name.lower().endswith(".png"):
            shutil.copyfile(os.path.join(source, item["exportedFileName"]),
                            os.path.join(destination, f"{device} - {name}"))
PYTHON
}

# Rewrites PNGs as exactly the pixels that App Store Connect expects, or fails.
#
# On the inner display of iPhone Duo, XCUITest saves the image sideways with a tag that says
# to rotate it, and leaves out the last row and column because the display's width and height
# are odd numbers. This applies the rotation, and fills in the missing row and column by
# repeating the ones next to them. Other images keep their pixels unchanged.
cat >"$work/normalize.swift" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO

func die(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func context(_ width: Int, _ height: Int, like image: CGImage) -> CGContext {
    // No alpha channel, since the App Store rejects images that have one
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        die("couldn't create a \(width)x\(height) image")
    }
    context.interpolationQuality = .none
    return context
}

let size = CommandLine.arguments[1].split(separator: "x").map { Int($0)! }
for path in CommandLine.arguments.dropFirst(2) {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let source = CGImageSourceCreateWithURL(url, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { die("couldn't read \(path)") }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    let orientation = properties?[kCGImagePropertyOrientation] as? Int ?? 1

    // The expected size, before rotation
    let (width, height) = orientation >= 5 ? (size[1], size[0]) : (size[0], size[1])
    let (missingX, missingY) = (width - image.width, height - image.height)
    guard (0...1).contains(missingX), (0...1).contains(missingY) else {
        die("\(path) is \(image.width)x\(image.height) with orientation \(orientation), expected \(size[0])x\(size[1])")
    }

    // Draw at the bottom right, then over that at the top left, which repeats the last row and column
    let filled = context(width, height, like: image)
    filled.draw(image, in: CGRect(x: missingX, y: 0, width: image.width, height: image.height))
    filled.draw(image, in: CGRect(x: 0, y: missingY, width: image.width, height: image.height))

    let upright = context(size[0], size[1], like: image)
    let (w, h) = (CGFloat(width), CGFloat(height))
    switch orientation {
    case 1: break
    case 3: upright.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h))
    case 6: upright.concatenate(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w))
    case 8: upright.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0))
    default: die("\(path) has unsupported orientation \(orientation)")
    }
    upright.draw(filled.makeImage()!, in: CGRect(x: 0, y: 0, width: width, height: height))

    guard let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else {
        die("couldn't write \(path)")
    }
    CGImageDestinationAddImage(destination, upright.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { die("couldn't write \(path)") }
}
SWIFT

# Prints the identifier of a new simulator that is ready for the tests
start_simulator() {
    set -e  # Bash turns this off inside $(...)
    local simulator
    simulator=$(xcrun simctl create "Screenshots $1" "$1" "$(newest_runtime "$1")")
    echo "$simulator" >>"$work/simulators"
    xcrun simctl bootstatus "$simulator" -b >"$work/$1 boot.log" 2>&1
    xcrun simctl status_bar "$simulator" override --time 9:41 \
        --dataNetwork wifi --wifiMode active --wifiBars 3 \
        --cellularMode active --cellularBars 4 \
        --batteryState discharging --batteryLevel 100
    echo "$simulator"
}

take_screenshots() {
    local simulator=$1 folder=$2 size=$3 hinge=${4#-} files
    # The first time that a test on a new simulator asks for dark mode, the simulator stays in
    # light mode. Starting in dark mode avoids that, and the tests can still switch to light.
    xcrun simctl ui "$simulator" appearance dark
    # xcodebuild passes TEST_RUNNER_X to the tests as X. Parallel testing is off because
    # it would run the tests on clones, which don't have the status bar settings.
    TEST_RUNNER_SCREENSHOT_HINGE="$hinge" xcodebuild test-without-building \
        -xctestrun "$xctestrun" \
        -destination "platform=iOS Simulator,id=$simulator" \
        -parallel-testing-enabled NO \
        -only-testing:BiggerNotesScreenshots \
        -resultBundlePath "$work/$folder.xcresult" \
        >"$work/$folder.log" 2>&1 || { grep 'error:' "$work/$folder.log" >&2 || true; die "tests failed on $folder"; }

    xcrun xcresulttool export attachments \
        --path "$work/$folder.xcresult" --output-path "$work/$folder attachments" >/dev/null
    mkdir "$work/$folder"
    collect "$work/$folder attachments" "$work/$folder" "$folder"
    files=("$work/$folder"/*.png)
    [[ -e "${files[0]}" ]] || die "the tests produced no screenshots on $folder"
    "$work/normalize" "$size" "${files[@]}"

    # Only replace the previous screenshots once the new ones are known to be good
    mkdir -p "$output/$folder"
    rm -f "${output:?}/${folder:?}"/*.png
    cp "${files[@]}" "$output/$folder/"
    echo "  $folder: ${#files[@]} screenshots, $size"
}

run_lane() {
    local config folder device size hinge simulator="" current=""
    for config in "$@"; do
        IFS='|' read -r folder device size hinge <<<"$config"
        if [[ "$device" != "$current" ]]; then
            [[ -z "$simulator" ]] || remove_simulator "$simulator"
            simulator=$(start_simulator "$device")
            current=$device
        fi
        take_screenshots "$simulator" "$folder" "$size" "$hinge"
    done
    remove_simulator "$simulator"
}

# Check that every simulator can be created before spending time on a build
for config in "${LANE_1[@]}" "${LANE_2[@]}"; do
    IFS='|' read -r folder device size hinge <<<"$config"
    [[ -n "$(newest_runtime "$device")" ]] ||
        die "no installed simulator runtime supports $device (see Xcode > Settings > Components)"
done

echo "Building..."
xcrun --sdk macosx swiftc -o "$work/normalize" "$work/normalize.swift"
xcodebuild build-for-testing \
    -project BiggerNotes.xcodeproj \
    -scheme BiggerNotes \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$work/DerivedData" \
    -only-testing:BiggerNotesScreenshots \
    >"$work/build.log" 2>&1 || { grep 'error:' "$work/build.log" >&2 || true; die "build failed"; }
xctestrun=$(find "$work/DerivedData/Build/Products" -maxdepth 1 -name '*.xctestrun' | head -1)
[[ -n "$xctestrun" ]] || die "the build produced no .xctestrun file"

echo "Taking screenshots..."
(trap - EXIT INT TERM; run_lane "${LANE_1[@]}") &
lanes+=($!)
(trap - EXIT INT TERM; run_lane "${LANE_2[@]}") &
lanes+=($!)

failed=0
for lane in "${lanes[@]}"; do
    wait "$lane" || failed=1
done
lanes=()
[[ $failed -eq 0 ]] || exit 1

echo "Done: $output"
