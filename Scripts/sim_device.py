"""Pick an iPhone simulator for the CI scripts.

Some Macs have a newest iOS runtime that only runs new kinds of iPhone (such as two-screen models), so this
looks through the runtimes from newest to oldest and takes the first one with a wanted, one-screen iPhone.
"""
import json
import subprocess

SKIP = ("Duo", "Fold", "Flip")


def pick(preferred, fallback):
    """Return (device type, runtime). `preferred` is a list of names; `fallback(name)` accepts any other."""
    listing = subprocess.run(["xcrun", "simctl", "list", "--json"], text=True, capture_output=True, check=True)
    data = json.loads(listing.stdout)
    runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and r["name"].startswith("iOS")]
    runtimes.sort(key=lambda r: tuple(int(x) for x in r["version"].split(".")), reverse=True)
    for runtime in runtimes:
        types = [d for d in runtime.get("supportedDeviceTypes", []) if d.get("productFamily") == "iPhone"] \
            or [d for d in data["devicetypes"] if d["name"].startswith("iPhone")]
        types = [d for d in types if not any(word in d["name"] for word in SKIP)]
        by_name = {d["name"]: d for d in types}
        for name in preferred:
            if name in by_name:
                return by_name[name], runtime
        others = [d for d in types if fallback(d["name"])]
        if others:
            return others[-1], runtime
        print(f"{runtime['name']} has none of the wanted iPhones: {', '.join(by_name) or 'none'}")
    print("::error title=No simulator::No one-screen iPhone simulator is installed on this Mac.")
    raise SystemExit(1)
