#!/usr/bin/env python3
"""Verify the App Store Connect API key authenticates.

Usage: asc-preflight.py <key.p8> <key-id> <issuer-id>
Prints only the HTTP status. 200 = key/issuer pair is valid;
401 = key or issuer mismatch. Stdlib + openssl for ES256.
"""
import base64
import json
import subprocess
import sys
import time
import urllib.error
import urllib.request

key_path, kid, iss = sys.argv[1], sys.argv[2], sys.argv[3]


def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


header = b64u(json.dumps({"alg": "ES256", "kid": kid, "typ": "JWT"}).encode())
now = int(time.time())
payload = b64u(json.dumps({
    "iss": iss, "iat": now, "exp": now + 600,
    "aud": "appstoreconnect-v1",
}).encode())
signing_input = f"{header}.{payload}".encode()
der = subprocess.run(
    ["openssl", "dgst", "-sha256", "-sign", key_path],
    input=signing_input, capture_output=True).stdout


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
    "https://api.appstoreconnect.apple.com/v1/apps?limit=1",
    headers={"Authorization": f"Bearer {jwt}"})
try:
    with urllib.request.urlopen(req) as resp:
        print(f"::notice::ASC API preflight HTTP {resp.status} "
              "(key authenticates)")
except urllib.error.HTTPError as e:
    print(f"::error::ASC API preflight HTTP {e.code} "
          "(key/issuer rejected)")
    sys.exit(1)
