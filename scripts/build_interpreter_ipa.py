"""package a sandboxed interpreter build for TrollStore or Filza"""

from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import tomllib


def main(signer, output, installer):
    target = {"trollstore": "ipa-arm64", "filza": "ipa"}[installer]
    bundle = tomllib.loads(Path("meow.toml").read_text())["ipa"][target]
    info = plistlib.loads(Path("app/Info.plist").read_bytes())
    info["YZInterpreterBuild"] = True
    # TrollStore skips the data container for no-sandbox apps, and iOS 15 can refuse dynamic-codesigning before main
    entitlements = {
        "com.apple.developer.web-browser": True,
        "keychain-access-groups": [info["CFBundleIdentifier"]],
    }
    with tempfile.TemporaryDirectory(dir="build", prefix=installer + "-") as directory:
        stage = Path(directory)
        executable = stage / info["CFBundleExecutable"]
        plist = stage / "Info.plist"
        rights = stage / "entitlements.plist"
        plist.write_bytes(plistlib.dumps(info))
        rights.write_bytes(plistlib.dumps(entitlements))
        files = {item["to"]: item["from"] for item in bundle["file"]}
        shutil.copy(files[executable.name], executable)
        subprocess.run([signer, "-S" + str(rights), executable], check=True)
        files[executable.name] = executable
        files[plist.name] = plist
        prefix = Path(bundle["prefix"])
        command = ["meow", "pack", "--format", "ipa", "--out", output]
        for item in bundle["file"]:
            command.extend(["--file", files[item["to"]], prefix / item["to"], item.get("mode", "644")])
        for item in bundle["tree"]:
            command.extend(["--tree", item["from"], prefix / item["to"]])
        subprocess.run(command, check=True)


if __name__ == "__main__":
    main(*sys.argv[1:])
