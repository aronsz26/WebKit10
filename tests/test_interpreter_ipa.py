"""check the final ipa, including the signature of the executable inside it"""

import plistlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import tomllib
import zipfile


def check(ipa, tc, installer):
    target, archs = {"trollstore": ("ipa-arm64", {"arm64"}), "filza": ("ipa", {"armv7", "arm64"})}[installer]
    prefix = "Payload/Yozora.app/"
    with zipfile.ZipFile(ipa) as archive, tempfile.TemporaryDirectory() as directory:
        names = archive.namelist()
        assert len(names) == len(set(names))
        assert all(path.startswith(prefix) or path == "Payload/" for path in names)
        assert archive.testzip() is None
        bundle = tomllib.loads(Path("meow.toml").read_text())["ipa"][target]
        expected = {item["to"] for item in bundle["file"]}
        for item in bundle["tree"]:
            root = Path(item["from"])
            expected.update(item["to"] + "/" + file.relative_to(root).as_posix() for file in root.rglob("*") if file.is_file())
        assert {name.removeprefix(prefix) for name in names if not name.endswith("/")} == expected
        info = plistlib.loads(archive.read(prefix + "Info.plist"))
        original = plistlib.loads(Path("app/Info.plist").read_bytes())
        assert info.pop("YZInterpreterBuild") is True
        assert info == original
        entry = archive.getinfo(prefix + info["CFBundleExecutable"])
        assert entry.external_attr >> 16 & 0o777 == 0o755
        binary = Path(directory) / "Yozora"
        with archive.open(entry) as source, binary.open("wb") as target:
            shutil.copyfileobj(source, target)
        assert set(subprocess.check_output([tc / "lipo", "-archs", binary], text=True).split()) == archs
        for arch in archs:
            thin = binary
            if len(archs) > 1:
                thin = Path(directory) / arch
                subprocess.run([tc / "lipo", binary, "-thin", arch, "-output", thin], check=True)
            rights = plistlib.loads(subprocess.check_output([tc / "ldid", "-e", thin]))
            assert rights == {"com.apple.developer.web-browser": True, "keychain-access-groups": [info["CFBundleIdentifier"]]}
            assert b"YZInterpreterBuild" in thin.read_bytes()
    print(installer, sorted(archs), "unchanged bundle identity and resources list, interpreter flag and sandboxed signature")


if __name__ == "__main__":
    check(sys.argv[1], Path(sys.argv[2]), sys.argv[3])
