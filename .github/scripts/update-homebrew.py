"""Verify a published In-out release and update ViGeng's Homebrew tap."""

import base64
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

SOURCE = "repos/ViGeng/inout"
TAP = "repos/ViGeng/homebrew-tap"
CASK = "Casks/inout.rb"
VERSION = r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}"
TEMPLATE = Path(__file__).with_name("inout.rb.in").read_text()


def api(endpoint, *, body=None, binary=False):
    command = ["gh", "api", "--hostname", "github.com", endpoint]
    if binary:
        command.extend(["-H", "Accept: application/octet-stream"])
    if body is not None:
        command.extend(["--method", "PUT", "--input", "-"])
    result = subprocess.check_output(command, input=json.dumps(body).encode() if body else None)
    return result if binary else json.loads(result)


def verified_digest(tag, archive):
    release = api(f"{SOURCE}/releases/tags/{tag}")
    commit = api(f"{SOURCE}/commits/refs/tags/{tag}")["sha"]
    marker = f"<!-- inout-release-commit: {commit} -->"
    if (release["draft"] or release["prerelease"] or release["tag_name"] != tag
            or marker not in (release["body"] or "").splitlines()):
        sys.exit("The published release must match the current tag and commit.")

    def download(name):
        matches = [a for a in release["assets"] if a["name"] == name]
        if len(matches) != 1 or matches[0]["state"] != "uploaded":
            sys.exit(f"The release must contain one finished upload named {name}.")
        asset = matches[0]
        data = api(f"{SOURCE}/releases/assets/{int(asset['id'])}", binary=True)
        if asset["digest"] != "sha256:" + hashlib.sha256(data).hexdigest():
            sys.exit(f"The downloaded {name} differs from the GitHub digest.")
        return data

    digest = hashlib.sha256(download(archive)).hexdigest()
    if download(archive + ".sha256") != f"{digest}  {archive}\n".encode():
        sys.exit("The ZIP does not match the published checksum.")
    return digest


def render(version, digest):
    return TEMPLATE.replace("@VERSION@", version).replace("@SHA256@", digest)


def update(tag):
    if not re.fullmatch("v" + VERSION, tag):
        sys.exit("The release tag must use vMAJOR.MINOR.PATCH.")
    version = tag[1:]
    digest = verified_digest(tag, f"inout-{version}-macos-universal.zip")
    desired = render(version, digest)

    # A missing entry in a complete tree permits creation. An API error never does.
    tree = api(f"{TAP}/git/trees/main?recursive=1")
    if tree["truncated"]:
        sys.exit("GitHub returned an incomplete tap tree.")
    current = next((entry for entry in tree["tree"] if entry["path"] == CASK), None)
    identity = {"name": "Wei Geng", "email": "wgeng6@gmail.com"}
    body = {
        "branch": "main", "message": f"inout {version}",
        "author": identity, "committer": identity,
        "content": base64.b64encode(desired.encode()).decode(),
    }
    if current:
        if current["mode"] != "100644":
            sys.exit("The cask must be a regular file.")
        # GitHub rejects the write if another maintainer replaced this blob.
        body["sha"] = current["sha"]
        old = api(f"{TAP}/git/blobs/{current['sha']}")
        text = base64.b64decode(old["content"]).decode()
        if text == desired:
            print(f"Homebrew already lists In-out {version} with the verified checksum.")
            return
        previous = re.search(rf'^  version "({VERSION})"$', text, re.MULTILINE)
        checksum = re.search(r'^  sha256 "([0-9a-f]{64})"$', text, re.MULTILINE)
        if not previous or not checksum or text != render(previous[1], checksum[1]):
            sys.exit("The cask has changed. Review it before updating the template.")
        if tuple(map(int, previous[1].split("."))) >= tuple(map(int, version.split("."))):
            sys.exit("The tap already has a newer version or a conflicting checksum.")

    api(f"{TAP}/contents/{CASK}", body=body)
    print(f"Homebrew now lists In-out {version} in vigeng/tap/inout.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Run python3 .github/scripts/update-homebrew.py vMAJOR.MINOR.PATCH.")
    update(sys.argv[1])
