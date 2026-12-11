#!/usr/bin/env python3
"""Install and launch the app in an iPhone simulator, check it stays running, and save a screenshot.

The camera doesn't work in the simulator, so this checks that the app starts and shows its screens
without crashing; measuring itself needs a real iPhone.
"""
import json
import os
import pathlib
import re
import subprocess
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUNDLE_ID = "com.wiantribe.measure"
APP = ROOT / "build/simulator/Build/Products/Debug-iphonesimulator/WianTribeMeasure.app"


def run(*args):
    result = subprocess.run(args, text=True, capture_output=True)
    if result.returncode != 0:
        message = (result.stderr or result.stdout).strip().replace("\n", " | ")[:900]
        print(f"::error title=simctl {args[2] if len(args) > 2 else ''}::{message}")
        raise SystemExit(result.returncode)
    return result.stdout.strip()


data = json.loads(run("xcrun", "simctl", "list", "--json"))
runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and "iOS" in r["name"]]
runtime = sorted(runtimes, key=lambda r: tuple(int(x) for x in r["version"].split(".")))[-1]
iphones = [d for d in runtime.get("supportedDeviceTypes", []) if d.get("productFamily") == "iPhone"] \
    or [d for d in data["devicetypes"] if d["name"].startswith("iPhone")]
# A plain one-screen iPhone, preferably a recent Pro (the kind with LiDAR, even though the simulator has no camera).
single = [d for d in iphones if not any(word in d["name"] for word in ("Duo", "Fold", "Flip"))] or iphones
by_name = {d["name"]: d for d in single}
device_type = next((by_name[name] for name in ("iPhone 17 Pro", "iPhone 16 Pro", "iPhone 15 Pro") if name in by_name), None) \
    or next((d for d in reversed(single) if "Pro" in d["name"] and "Max" not in d["name"]), single[-1])
print(f"Simulator: {device_type['name']} on {runtime['name']}")
device = run("xcrun", "simctl", "create", "WianTribe Measure QA", device_type["identifier"], runtime["identifier"])
try:
    run("xcrun", "simctl", "boot", device)
    run("xcrun", "simctl", "bootstatus", device, "-b")
    run("xcrun", "simctl", "install", device, str(APP))
    run("xcrun", "simctl", "status_bar", device, "override", "--time", "9:41", "--batteryState", "charged",
        "--batteryLevel", "100")
    launched = run("xcrun", "simctl", "launch", device, BUNDLE_ID)
    print(launched)
    pid = launched.split(":")[-1].strip()
    time.sleep(12)
    try:
        os.kill(int(pid), 0)  # Simulator apps run as Mac processes, so the Mac can see if it's still alive.
    except (ValueError, ProcessLookupError):
        print("::error title=App crashed::The app quit within 12 seconds of launching in the simulator.")
        raise SystemExit(1)
    except PermissionError:
        pass
    output = ROOT / "build/output"
    output.mkdir(parents=True, exist_ok=True)
    shot = ["xcrun", "simctl", "io", device, "screenshot", str(output / "Launch-iPhone.png")]
    result = subprocess.run(shot, text=True, capture_output=True)
    if result.returncode != 0 and "--display=" in result.stderr:
        # Devices with two screens need the main screen named.
        primary = re.search(r"--display=(\S+)\s+\S+\s+\(primary\)", result.stderr)
        result = subprocess.run(shot[:5] + [f"--display={primary.group(1) if primary else '1'}"] + shot[5:],
                                text=True, capture_output=True)
    if result.returncode != 0:
        print(f"::warning title=No screenshot::{(result.stderr or result.stdout).strip()[:300]}")
    print("App launched in the simulator and kept running")
finally:
    subprocess.run(["xcrun", "simctl", "shutdown", device], check=False)
    subprocess.run(["xcrun", "simctl", "delete", device], check=False)
