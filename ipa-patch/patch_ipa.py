"""Give a finished, unsigned IPA a new display name, icon and version.

Usage: patch_ipa.py IN.ipa OUT.ipa ICON_DIR NAME VERSION BUILD
The app's code, bundle identifier and all other files stay as they are.
"""
import plistlib
import re
import sys
import zipfile
from pathlib import Path


def patch(source, target, icon_dir, name, version, build):
    icons = sorted(Path(icon_dir).glob("AppIcon*.png"))
    if not icons:
        sys.exit("No icons found")
    with zipfile.ZipFile(source) as old:
        plists = [n for n in old.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", n)]
        if len(plists) != 1:
            sys.exit(f"Expected one app, found {plists}")
        root = plists[0].removesuffix("Info.plist")
        if any(n.startswith((root + "_CodeSignature/", root + "embedded.mobileprovision")) for n in old.namelist()):
            sys.exit("The IPA is signed; changing it would break the signature")
        if root + "Assets.car" in old.namelist():
            sys.exit("The app has an asset catalog; its icon could win over the new one")

        info = plistlib.loads(old.read(plists[0]))
        identifier = info["CFBundleIdentifier"]
        info["CFBundleDisplayName"] = name
        info["CFBundleShortVersionString"] = version
        info["CFBundleVersion"] = build
        names = sorted({p.name.split("@")[0] for p in icons})
        info["CFBundleIcons"] = {"CFBundlePrimaryIcon": {"CFBundleIconFiles": names}}

        with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as new:
            for item in old.infolist():
                data = old.read(item)
                if item.filename == plists[0]:
                    data = plistlib.dumps(info, fmt=plistlib.FMT_BINARY)
                new.writestr(item, data)
            for icon in icons:
                entry = zipfile.ZipInfo(root + icon.name, (2026, 12, 28, 0, 0, 0))
                entry.external_attr = 0o100644 << 16
                new.writestr(entry, icon.read_bytes())

    # Check the result: only Info.plist differs, only the icons are new.
    with zipfile.ZipFile(source) as old, zipfile.ZipFile(target) as new:
        assert new.testzip() is None
        changed = [n for n in old.namelist() if old.read(n) != new.read(n)]
        added = sorted(set(new.namelist()) - set(old.namelist()))
        assert changed == plists and added == sorted(root + p.name for p in icons)
        assert all(old.getinfo(n).external_attr == new.getinfo(n).external_attr for n in old.namelist())
        done = plistlib.loads(new.read(plists[0]))
        assert done["CFBundleIdentifier"] == identifier
        mode = new.getinfo(root + done["CFBundleExecutable"]).external_attr >> 16
        assert mode & 0o111, "The app's program is not executable"
    print(f"{done['CFBundleDisplayName']} {version} ({build}), {identifier}, "
          f"program {done['CFBundleExecutable']} mode {mode:o}, changed {changed}, {len(added)} icons added, "
          f"iOS {done.get('MinimumOSVersion')}")


if __name__ == "__main__":
    patch(*sys.argv[1:])
