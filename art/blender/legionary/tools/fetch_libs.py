#!/usr/bin/env python3
"""Download and extract the Debian .deb packages Blender needs, without root.

Picks the newest amd64 build from the Debian pool directory listing and
unpacks it into ~/tools/libs, so Blender can find the shared libraries through
LD_LIBRARY_PATH.
"""
import html
import os
import re
import subprocess
import sys
import urllib.request

POOL = "https://deb.debian.org/debian/pool/main"
DEST = os.path.expanduser("~/tools/libs")
DEBS = os.path.expanduser("~/tools/debs")

# package -> pool subdirectory
PKGS = {
    "libx11-6": "libx/libx11",
    "libx11-data": "libx/libx11",
    "libxrender1": "libx/libxrender",
    "libxext6": "libx/libxext",
    "libxfixes3": "libx/libxfixes",
    "libxi6": "libx/libxi",
    "libxxf86vm1": "libx/libxxf86vm",
    "libxcb1": "libx/libxcb",
    "libxau6": "libx/libxau",
    "libxdmcp6": "libx/libxdmcp",
    "libbsd0": "libb/libbsd",
    "libmd0": "libm/libmd",
    "libxkbcommon0": "libx/libxkbcommon",
    "libsm6": "libs/libsm",
    "libice6": "libi/libice",
    "libdrm2": "libd/libdrm",
    "libexpat1": "libe/libexpat",
    "libzstd1": "libz/libzstd",
    "liblzma5": "libl/liblzma",
}


def listing(path):
    url = "%s/%s/" % (POOL, path)
    with urllib.request.urlopen(url, timeout=30) as r:
        return r.read().decode("utf-8", "replace")


def newest(pkg, path):
    txt = listing(path)
    pat = re.compile(re.escape(pkg) + r"_[^\"<>]*_amd64\.deb")
    def key(n):
        return tuple((0, int(p)) if p.isdigit() else (1, p)
                     for p in re.split(r"[._~+]", n))

    names = sorted(set(pat.findall(html.unescape(txt))), key=key)
    return names[-1] if names else None


def fetch(pkg, path):
    name = newest(pkg, path)
    if not name:
        print("MISSING", pkg)
        return None
    out = os.path.join(DEBS, name)
    if not os.path.exists(out):
        url = "%s/%s/%s" % (POOL, path, name)
        print("GET", name)
        urllib.request.urlretrieve(url, out)
    subprocess.run(["dpkg-deb", "-x", out, DEST], check=True)
    return name


def main():
    os.makedirs(DEBS, exist_ok=True)
    os.makedirs(DEST, exist_ok=True)
    for pkg, path in PKGS.items():
        fetch(pkg, path)
    print("DONE")


if __name__ == "__main__":
    sys.exit(main())
