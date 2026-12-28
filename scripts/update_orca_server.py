#!/usr/bin/env python3
"""Update both Orca server resources together from one verified release."""

import hashlib
import json
import re
import sys
import urllib.request
from pathlib import Path

BASE = "https://github.com/stablyai/orca/releases/download"
MANIFEST = "orca-server-sha256sums.txt"
ARCHIVES = ("orca-server-linux-x64.tar.gz", "orca-server-linux-arm64.tar.gz")
VERSION = re.compile(r"^\d+\.\d+\.\d+$")
DIGEST = re.compile(r"^[0-9a-f]{64}$")


def version_tuple(version):
    if not VERSION.fullmatch(version):
        raise ValueError(f"Unexpected Orca version: {version!r}")
    return tuple(map(int, version.split(".")))


def release_assets(release):
    tag = release.get("tag_name", "")
    if release.get("draft") is not False or release.get("prerelease") is not False or not tag.startswith("v"):
        raise ValueError("The release must be a published stable v<version> release")
    version = tag[1:]
    version_tuple(version)
    assets = {}
    for name in (MANIFEST, *ARCHIVES):
        matches = [asset for asset in release.get("assets", []) if asset.get("name") == name]
        if len(matches) != 1:
            raise ValueError(f"Release must contain exactly one {name}")
        asset = matches[0]
        if asset.get("browser_download_url") != f"{BASE}/{tag}/{name}":
            raise ValueError(f"Unexpected URL for {name}")
        digest = asset.get("digest") or ""
        if not digest.startswith("sha256:") or not DIGEST.fullmatch(digest[7:]):
            raise ValueError(f"Release has no valid SHA-256 for {name}")
        assets[name] = (asset["browser_download_url"], digest[7:])
    return version, assets


def download_verified(url, expected_digest, *, capture=False):
    request = urllib.request.Request(url, headers={"User-Agent": "homebrew-octavo-orca-bump"})
    digest = hashlib.sha256()
    content = bytearray()
    with urllib.request.urlopen(request, timeout=120) as response:
        while chunk := response.read(1024 * 1024):
            digest.update(chunk)
            if capture:
                content.extend(chunk)
                if len(content) > 1024 * 1024:
                    raise ValueError("Orca checksum manifest is unexpectedly large")
    if digest.hexdigest() != expected_digest:
        raise ValueError(f"Downloaded SHA-256 does not match the release: {url}")
    return bytes(content)


def manifest_checksums(content):
    checksums = {}
    for line in content.decode("utf-8").splitlines():
        match = re.fullmatch(r"([0-9a-f]{64})\s+\*?([^/\s]+)", line)
        if not match:
            raise ValueError("Unexpected or duplicate entry in Orca checksum manifest")
        if match[2] in ARCHIVES:
            if match[2] in checksums:
                raise ValueError("Unexpected or duplicate entry in Orca checksum manifest")
            checksums[match[2]] = match[1]
    if set(checksums) != set(ARCHIVES):
        raise ValueError("Orca checksum manifest must contain both server archives")
    return checksums


def formula_version(formula):
    pattern = rf'^  url "{re.escape(BASE)}/v(\d+\.\d+\.\d+)/{re.escape(MANIFEST)}"$'
    matches = re.findall(pattern, formula, flags=re.MULTILINE)
    if len(matches) != 1:
        raise ValueError("Formula must have exactly one versioned manifest URL")
    version_tuple(matches[0])
    return matches[0]


def rewrite_formula(formula, current, new, checksums):
    if formula_version(formula) != current:
        raise ValueError("Formula version changed during the update")

    def replace_one(text, pattern, replacement, name):
        result, count = re.subn(pattern, replacement, text, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"Formula must contain exactly one matching {name} stanza")
        return result

    for name in (MANIFEST, *ARCHIVES):
        old_url = f"{BASE}/v{current}/{name}"
        new_url = f"{BASE}/v{new}/{name}"
        if name == MANIFEST:
            pattern = rf'(^  url "){re.escape(old_url)}("\n  sha256 ")[0-9a-f]{{64}}("$)'
            replacement = lambda m, url=new_url, digest=checksums[name]: f'{m[1]}{url}{m[2]}{digest}{m[3]}'
        else:
            pattern = rf'(^      url "){re.escape(old_url)}("\n      sha256 ")[0-9a-f]{{64}}("$)'
            replacement = lambda m, url=new_url, digest=checksums[name]: f'{m[1]}{url}{m[2]}{digest}{m[3]}'
        formula = replace_one(formula, pattern, replacement, name)
    return formula


def update(formula_path, release, download=download_verified):
    formula = formula_path.read_text()
    current = formula_version(formula)
    new, assets = release_assets(release)
    if version_tuple(new) <= version_tuple(current):
        print(f"Orca server {current} is already at or newer than {new}")
        return False

    manifest_url, manifest_sha = assets[MANIFEST]
    checksums = manifest_checksums(download(manifest_url, manifest_sha, capture=True))
    checksums[MANIFEST] = manifest_sha
    for name in ARCHIVES:
        url, release_sha = assets[name]
        if checksums[name] != release_sha:
            raise ValueError(f"Manifest and release disagree for {name}")
        download(url, release_sha)

    result = rewrite_formula(formula, current, new, checksums)
    formula_path.write_text(result)
    print(f"Updated Orca server {current} to {new}, including both Linux archives")
    return True


def main():
    if len(sys.argv) != 3:
        raise ValueError("Usage: update_orca_server.py FORMULA RELEASE_JSON")
    formula = Path(sys.argv[1])
    release = json.loads(Path(sys.argv[2]).read_text())
    update(formula, release)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as exc:
        sys.exit(f"Orca server bump failed: {exc}")
