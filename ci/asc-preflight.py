#!/usr/bin/env python3
"""Verify the App Store Connect API key authenticates.

Usage: asc-preflight.py <key.p8> <key-id> <issuer-id>
Prints only the HTTP status. 200 = key/issuer pair is valid;
401 = key or issuer mismatch. Stdlib + openssl for ES256.
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

if len(sys.argv) != 4:
    sys.exit("usage: asc-preflight.py <key.p8> <key-id> <issuer-id>")
key_path, kid, iss = sys.argv[1], sys.argv[2], sys.argv[3]
if not os.path.isfile(key_path):
    sys.exit(f"key file not found: {key_path} "
             "(check the path — downloads usually land in ~/Downloads)")


def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


header = b64u(json.dumps({"alg": "ES256", "kid": kid, "typ": "JWT"}).encode())
now = int(time.time())
payload = b64u(json.dumps({
    "iss": iss, "iat": now, "exp": now + 600,
    "aud": "appstoreconnect-v1",
}).encode())
signing_input = f"{header}.{payload}".encode()
signed = subprocess.run(
    ["openssl", "dgst", "-sha256", "-sign", key_path],
    input=signing_input, capture_output=True)
if signed.returncode != 0 or not signed.stdout:
    detail = signed.stderr.decode(errors="replace").strip().splitlines()
    sys.exit("openssl could not sign with that key file"
             + (f": {detail[0]}" if detail else "")
             + " — check it is the unmodified .p8 from Apple")
der = signed.stdout


def read_int(d, i):
    assert d[i] == 0x02
    ln = d[i + 1]
    v = d[i + 2:i + 2 + ln]
    return v.lstrip(b"\x00").rjust(32, b"\x00"), i + 2 + ln


assert der[0] == 0x30
r, i = read_int(der, 2)
s, i = read_int(der, i)
jwt = signing_input.decode() + "." + b64u(r + s)

req = urllib.request.Request(
    "https://api.appstoreconnect.apple.com/v1/apps?limit=50&fields[apps]=bundleId,name",
    headers={"Authorization": f"Bearer {jwt}"})
try:
    with urllib.request.urlopen(req) as resp:
        data=json.load(resp)
        apps=[a["attributes"]["bundleId"] for a in data.get("data",[])]
        print(f"::notice::ASC API preflight HTTP {resp.status} "
              f"apps={','.join(apps) or 'none'}")
        # Export with destination=upload fails with the opaque
        # "Error Downloading App Information" when no App Store
        # Connect app record matches the archive's bundle ID.
        # Fail here instead, in seconds, naming what Apple sees.
        expected = "com.taastro.taleveler"
        if expected not in apps:
            print(f"::error::No App Store Connect app record for "
                  f"{expected}; records visible to this key: "
                  f"{','.join(apps) or 'none'} — create/fix the app "
                  f"record with exactly that bundle ID, then redispatch")
            sys.exit(2)
except urllib.error.HTTPError as e:
    print(f"::error::ASC API preflight HTTP {e.code} "
          "(key/issuer rejected)")
    sys.exit(1)
