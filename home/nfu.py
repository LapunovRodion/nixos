import base64
import json
from pathlib import Path
import re
import subprocess
import sys
from tempfile import NamedTemporaryFile
from urllib.request import Request, urlopen


RELEASE_URL = "https://api.github.com/repos/Snowy-Fluffy/freshGram/releases/latest"


def version_tuple(version):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError(f"unsupported version: {version}")
    return tuple(map(int, version.split(".")))


def update_freshgram(pin_path):
    current = json.loads(pin_path.read_text())
    request = Request(RELEASE_URL, headers={"Accept": "application/vnd.github+json"})
    with urlopen(request, timeout=10) as response:
        release = json.load(response)

    version = release["tag_name"].removeprefix("v")
    if version_tuple(version) <= version_tuple(current["version"]):
        print(f"FreshGram: keeping {current['version']} (latest: {version})", flush=True)
        return

    digest = next(
        (asset.get("digest") for asset in release["assets"] if asset["name"] == "freshGram.AppImage"),
        None,
    )
    if not isinstance(digest, str) or not re.fullmatch(r"sha256:[a-f0-9]{64}", digest):
        raise ValueError("release has no valid SHA-256 for freshGram.AppImage")

    sri = base64.b64encode(bytes.fromhex(digest.removeprefix("sha256:"))).decode("ascii")
    pin = {"version": version, "hash": f"sha256-{sri}"}
    with NamedTemporaryFile(mode="w", dir=pin_path.parent, delete=False) as temporary:
        temp_path = Path(temporary.name)
        try:
            json.dump(pin, temporary, indent=2)
            temporary.write("\n")
            temporary.close()
            temp_path.chmod(pin_path.stat().st_mode & 0o777)
            temp_path.replace(pin_path)
        finally:
            temp_path.unlink(missing_ok=True)
    print(f"FreshGram: {current['version']} → {version}", flush=True)


def main(nix, flake, default_inputs, *targets):
    update_failed = False
    if not targets or "freshgram" in targets:
        try:
            update_freshgram(Path(flake) / "pkgs/freshgram-release.json")
        except (OSError, ValueError, KeyError, TypeError) as error:
            print(f"nfu: FreshGram left unchanged: {error}", file=sys.stderr)
            update_failed = True

    inputs = [target for target in targets if target != "freshgram"] if targets else json.loads(default_inputs)
    if inputs:
        return subprocess.run([nix, "flake", "update", *inputs, "--flake", flake]).returncode
    return int(update_failed)


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
