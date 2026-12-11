#!/usr/bin/env python3
"""Get App Store Connect ready before a TestFlight upload.

1. Registers the bundle ID (com.wiantribe.measure) if it isn't registered yet.
2. Checks the app exists in App Store Connect, and explains how to create it if not
   (Apple doesn't let an API key create apps).

Uses the App Store Connect API key from the GitHub secrets. Only the Python standard library and the
openssl command are needed. Never prints the key.
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.wiantribe.measure")
APP_NAME = os.environ.get("APP_NAME", "WianTribe Measure")
KEY_PATH = sys.argv[1] if len(sys.argv) > 1 else ""
KEY_ID = os.environ.get("ASC_KEY_ID", "").strip()
ISSUER_ID = os.environ.get("ASC_ISSUER_ID", "").strip()
API = "https://api.appstoreconnect.apple.com"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(signature: bytes) -> bytes:
    """openssl writes ECDSA signatures as DER; JWT wants the two 32-byte numbers side by side."""
    if signature[0] != 0x30:
        raise ValueError("unexpected signature format")
    index = 2 + (signature[1] & 0x7F if signature[1] & 0x80 else 0)

    def read_integer(i):
        if signature[i] != 0x02:
            raise ValueError("unexpected signature format")
        length = signature[i + 1]
        return signature[i + 2:i + 2 + length], i + 2 + length

    r, index = read_integer(index)
    s, index = read_integer(index)
    return r.lstrip(b"\x00").rjust(32, b"\x00") + s.lstrip(b"\x00").rjust(32, b"\x00")


def token() -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}).encode())
    payload = b64url(json.dumps({"iss": ISSUER_ID, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{header}.{payload}".encode()
    result = subprocess.run(["openssl", "dgst", "-sha256", "-sign", KEY_PATH, "-binary"], input=signing_input,
                            capture_output=True)
    if result.returncode != 0:
        fail("Couldn't sign with the API key. Check the ASC_KEY_P8 secret holds the whole .p8 file.")
    return f"{header}.{payload}.{b64url(der_to_raw(result.stdout))}"


def fail(message: str):
    print(f"::error title=App Store Connect::{message}")
    sys.exit(1)


def api(method: str, path: str, body=None):
    request = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None)
    request.add_header("Authorization", f"Bearer {TOKEN}")
    request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        detail = error.read().decode(errors="replace")[:600]
        if error.code == 401:
            fail("Apple rejected the API key. Check the ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8 secrets.")
        if error.code == 403:
            fail("The API key isn't allowed to do this. Give the key the Admin role in App Store Connect → Users and Access → Integrations.")
        fail(f"App Store Connect answered {error.code}: {detail}")


if not (KEY_PATH and KEY_ID and ISSUER_ID):
    fail("The API key details are missing.")
TOKEN = token()

query = urllib.parse.urlencode({"filter[identifier]": BUNDLE_ID, "limit": 200})
found = [item for item in api("GET", f"/v1/bundleIds?{query}").get("data", [])
         if item.get("attributes", {}).get("identifier") == BUNDLE_ID]
if found:
    print(f"Bundle ID {BUNDLE_ID} is registered.")
else:
    api("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": BUNDLE_ID, "name": APP_NAME, "platform": "IOS"}}})
    print(f"::notice title=Bundle ID registered::Registered {BUNDLE_ID} in your Apple Developer account.")

query = urllib.parse.urlencode({"filter[bundleId]": BUNDLE_ID, "limit": 1})
apps = api("GET", f"/v1/apps?{query}").get("data", [])
if not apps:
    fail(f"Create the app in App Store Connect first: Apps → + → New App → iOS, name \"{APP_NAME}\" "
         f"(add a word if it's taken), language English, Bundle ID {BUNDLE_ID}, SKU wiantribe-measure. "
         "Then run this workflow again.")
print(f"App Store Connect app found: {apps[0].get('attributes', {}).get('name', APP_NAME)}")
