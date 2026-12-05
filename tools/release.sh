#!/bin/sh
# Build Windows/Linux/Mac, package them, and publish a GitHub release.
#   sh tools/release.sh v1.0.0            (build + package + publish)
#   sh tools/release.sh v1.0.0 --dry      (build + package only)
set -e
cd "$(dirname "$0")/.."
TAG=${1:?usage: release.sh vX.Y.Z [--dry]}
VER=${TAG#v}
grep -q "const VERSION := \"$VER\"" scripts/g.gd || { echo "scripts/g.gd VERSION is not $VER"; exit 1; }
rm -rf build/windows build/linux build/mac build/pkg
mkdir -p build/windows build/linux build/mac build/pkg
godot --headless --path . --export-release "Windows Desktop" build/windows/Threshold2D.exe
godot --headless --path . --export-release "Linux" build/linux/Threshold2D.x86_64
godot --headless --path . --export-release "macOS" build/mac/Threshold2D.zip
python3 - "$TAG" <<'PY'
import sys, zipfile, tarfile, shutil, os
tag = sys.argv[1]
pkg = "build/pkg"
# Windows
with zipfile.ZipFile(f"{pkg}/Threshold2D-{tag}-Windows.zip", "w", zipfile.ZIP_DEFLATED) as z:
    z.write("build/windows/Threshold2D.exe", "Threshold2D-Windows/Threshold2D.exe")
    z.write("HOW_TO_PLAY.txt", "Threshold2D-Windows/HOW_TO_PLAY.txt")
# Linux
d = f"{pkg}/Threshold2D-Linux"
os.makedirs(d, exist_ok=True)
for f in ["build/linux/Threshold2D.x86_64", "install.sh", "icon.png", "HOW_TO_PLAY.txt"]:
    shutil.copy2(f, d)
os.chmod(f"{d}/Threshold2D.x86_64", 0o755)
os.chmod(f"{d}/install.sh", 0o755)
with tarfile.open(f"{pkg}/Threshold2D-{tag}-Linux.tar.gz", "w:gz") as t:
    t.add(d, "Threshold2D-Linux")
# Mac: Godot's zip already keeps the app's permissions
shutil.copy2("build/mac/Threshold2D.zip", f"{pkg}/Threshold2D-{tag}-Mac.zip")
print("packaged", tag)
PY
ls -la build/pkg
[ "${2:-}" = "--dry" ] && exit 0
gh release create "$TAG" build/pkg/Threshold2D-"$TAG"-*.* --latest --title "THRESHOLD $TAG" --notes-file build/notes.md
