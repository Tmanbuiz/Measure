#!/usr/bin/env python3
"""Take App Store screenshots in English and French on the largest iPhone simulator.

The app's screenshot mode (Sources/App/ScreenshotMode.swift) shows sample data for each scene.
Screenshots go to build/screenshots/<language>-<number>-<scene>.png. The camera screens need a real
iPhone, so take those on the phone.
"""
import pathlib
import subprocess
import time

from sim_device import pick

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUNDLE_ID = "com.wiantribe.measure"
APP = ROOT / "build/simulator/Build/Products/Debug-iphonesimulator/WianTribeMeasure.app"
OUTPUT = ROOT / "build/screenshots"
SCENES = ["home", "windows", "curtains", "listing", "rooms", "saved", "tutorial"]
LANGUAGES = [("en", "en_US"), ("fr", "fr_CA")]
# A screen that hasn't drawn yet (white, with only the status bar) is about 80 KB; real screens are 160 KB or more.
BLANK_BYTES = 120_000


def run(*args, check=True):
    result = subprocess.run(args, text=True, capture_output=True)
    if check and result.returncode != 0:
        message = (result.stderr or result.stdout).strip().replace("\n", " | ")[:900]
        print(f"::error title=simctl::{message}")
        raise SystemExit(result.returncode)
    return result.stdout.strip()


def capture(path):
    """Screenshot once the screen has settled: two captures in a row the same, and not a blank launch screen."""
    previous = None
    for _ in range(7):
        run("xcrun", "simctl", "io", device, "screenshot", "--type=png", str(path))
        data = path.read_bytes()
        if len(data) > BLANK_BYTES and data == previous:
            print(f"Saved {path.name}")
            return
        previous = data
        time.sleep(2)
    # Never publish screenshots that were blank or had not finished rendering.
    if len(previous or b"") < BLANK_BYTES:
        print(f"::error title=Blank screenshot::{path.name} is too small to represent the rendered app")
    else:
        print(f"::error title=Unsettled screenshot::{path.name} changed for every capture")
    raise SystemExit(1)


# The App Store needs 6.9-inch screenshots (1320 x 2868); the newest Pro Max has that screen.
device_type, runtime = pick(["iPhone 17 Pro Max", "iPhone 16 Pro Max"], lambda name: name.endswith("Pro Max"))
print(f"Simulator: {device_type['name']} on {runtime['name']}")
device = run("xcrun", "simctl", "create", "WianTribe Measure Screenshots", device_type["identifier"], runtime["identifier"])
OUTPUT.mkdir(parents=True, exist_ok=True)
try:
    run("xcrun", "simctl", "boot", device)
    run("xcrun", "simctl", "bootstatus", device, "-b")
    run("xcrun", "simctl", "install", device, str(APP))
    run("xcrun", "simctl", "status_bar", device, "override", "--time", "9:41", "--dataNetwork", "wifi",
        "--wifiMode", "active", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4",
        "--operatorName", "", "--batteryState", "discharging", "--batteryLevel", "100")
    first = True
    for language, locale in LANGUAGES:
        for number, scene in enumerate(SCENES, start=1):
            run("xcrun", "simctl", "launch", "--terminate-running-process", device, BUNDLE_ID,
                "-screenshot", scene, "-AppleLanguages", f"({language})", "-AppleLocale", locale)
            time.sleep(8 if first else 3)
            first = False
            path = OUTPUT / f"{language}-{number}-{scene}.png"
            capture(path)
        run("xcrun", "simctl", "terminate", device, BUNDLE_ID, check=False)
    size = run("sips", "-g", "pixelWidth", "-g", "pixelHeight", str(OUTPUT / "en-1-home.png"))
    print(size)
finally:
    subprocess.run(["xcrun", "simctl", "shutdown", device], check=False)
    subprocess.run(["xcrun", "simctl", "delete", device], check=False)
