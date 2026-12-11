#!/usr/bin/env python3
"""Take App Store screenshots in English and French on the largest iPhone simulator.

The app's screenshot mode (Sources/App/ScreenshotMode.swift) shows sample data for each scene.
Screenshots go to build/screenshots/<language>-<number>-<scene>.png. The camera screens need a real
iPhone, so take those on the phone.
"""
import json
import pathlib
import subprocess
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUNDLE_ID = "com.wiantribe.measure"
APP = ROOT / "build/simulator/Build/Products/Debug-iphonesimulator/WianTribeMeasure.app"
OUTPUT = ROOT / "build/screenshots"
SCENES = ["windows", "curtains", "listing", "rooms", "saved", "tutorial"]
LANGUAGES = [("en", "en_US"), ("fr", "fr_CA")]


def run(*args, check=True):
    result = subprocess.run(args, text=True, capture_output=True)
    if check and result.returncode != 0:
        message = (result.stderr or result.stdout).strip().replace("\n", " | ")[:900]
        print(f"::error title=simctl::{message}")
        raise SystemExit(result.returncode)
    return result.stdout.strip()


data = json.loads(run("xcrun", "simctl", "list", "--json"))
runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and "iOS" in r["name"]]
runtime = sorted(runtimes, key=lambda r: tuple(int(x) for x in r["version"].split(".")))[-1]
iphones = [d for d in runtime.get("supportedDeviceTypes", []) if d.get("productFamily") == "iPhone"] \
    or [d for d in data["devicetypes"] if d["name"].startswith("iPhone")]
names = [d["name"] for d in iphones]
# The App Store needs 6.9-inch screenshots (1320 x 2868); the newest Pro Max has that screen.
choice = next((n for n in ("iPhone 17 Pro Max", "iPhone 16 Pro Max") if n in names), None) \
    or next((n for n in reversed(names) if n.endswith("Pro Max")), names[-1])
device_type = next(d for d in iphones if d["name"] == choice)
print(f"Simulator: {choice} on {runtime['name']}")
device = run("xcrun", "simctl", "create", "WianTribe Measure Screenshots", device_type["identifier"], runtime["identifier"])
OUTPUT.mkdir(parents=True, exist_ok=True)
try:
    run("xcrun", "simctl", "boot", device)
    run("xcrun", "simctl", "bootstatus", device, "-b")
    run("xcrun", "simctl", "install", device, str(APP))
    run("xcrun", "simctl", "status_bar", device, "override", "--time", "9:41", "--dataNetwork", "wifi",
        "--wifiMode", "active", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4",
        "--operatorName", "", "--batteryState", "charged", "--batteryLevel", "100")
    first = True
    for language, locale in LANGUAGES:
        for number, scene in enumerate(SCENES, start=1):
            run("xcrun", "simctl", "launch", "--terminate-running-process", device, BUNDLE_ID,
                "-screenshot", scene, "-AppleLanguages", f"({language})", "-AppleLocale", locale)
            time.sleep(10 if first else 5)
            first = False
            path = OUTPUT / f"{language}-{number}-{scene}.png"
            run("xcrun", "simctl", "io", device, "screenshot", str(path))
            print(f"Saved {path.name}")
        run("xcrun", "simctl", "terminate", device, BUNDLE_ID, check=False)
    size = run("sips", "-g", "pixelWidth", "-g", "pixelHeight", str(OUTPUT / "en-1-windows.png"))
    print(size)
finally:
    subprocess.run(["xcrun", "simctl", "shutdown", device], check=False)
    subprocess.run(["xcrun", "simctl", "delete", device], check=False)
