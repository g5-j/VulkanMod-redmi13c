#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/build/android-26.1.2"
LIB="$WORK/lib"
CLASSES="$WORK/classes"
MERGE="$WORK/merge"
VERSION_ID="CEmnv55N"

mkdir -p "$LIB" "$CLASSES" "$MERGE"

echo "==> Downloading the official VulkanMod 0.6.8+26.1.2 JAR..."
curl --fail --location --retry 3 \
  "https://api.modrinth.com/v2/version/$VERSION_ID" \
  -o "$WORK/version.json"

python3 - "$WORK/version.json" "$WORK" <<'PY'
import hashlib, json, pathlib, sys, urllib.request
meta = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert meta.get("id") == "CEmnv55N"
assert meta.get("version_number") == "0.6.8+26.1.2"
file = next((f for f in meta.get("files", []) if f.get("primary")), meta["files"][0])
target = pathlib.Path(sys.argv[2]) / "VulkanMod-0.6.8+26.1.2.jar"
urllib.request.urlretrieve(file["url"], target)
expected = file.get("hashes", {}).get("sha512")
if expected:
    actual = hashlib.sha512(target.read_bytes()).hexdigest()
    if actual.lower() != expected.lower():
        raise SystemExit("Official VulkanMod JAR SHA-512 mismatch")
print(f"Verified {target.name}: {target.stat().st_size} bytes")
PY

JAR="$WORK/VulkanMod-0.6.8+26.1.2.jar"
PATCHED="$WORK/VulkanMod-0.6.8+26.1.2-Android-patch.jar"

download() {
  local url="$1"
  local dest="$2"
  if [ ! -s "$dest" ]; then
    curl --fail --location --retry 3 --retry-delay 2 "$url" -o "$dest"
  fi
}

echo "==> Downloading compile-time libraries (LWJGL 3.4.1)..."
download "https://repo.maven.apache.org/maven2/org/lwjgl/lwjgl/3.4.1/lwjgl-3.4.1.jar" "$LIB/lwjgl-3.4.1.jar"
download "https://repo.maven.apache.org/maven2/org/lwjgl/lwjgl-vulkan/3.4.1/lwjgl-vulkan-3.4.1.jar" "$LIB/lwjgl-vulkan-3.4.1.jar"
download "https://repo.maven.apache.org/maven2/org/joml/joml/1.10.8/joml-1.10.8.jar" "$LIB/joml-1.10.8.jar"
download "https://repo.maven.apache.org/maven2/org/apache/logging/log4j/log4j-api/2.24.3/log4j-api-2.24.3.jar" "$LIB/log4j-api-2.24.3.jar"
download "https://maven.fabricmc.net/net/fabricmc/sponge-mixin/0.16.5+mixin.0.8.7/sponge-mixin-0.16.5+mixin.0.8.7.jar" "$LIB/sponge-mixin-0.16.5+mixin.0.8.7.jar"

CP="$JAR:$LIB/lwjgl-3.4.1.jar:$LIB/lwjgl-vulkan-3.4.1.jar:$LIB/joml-1.10.8.jar:$LIB/log4j-api-2.24.3.jar:$LIB/sponge-mixin-0.16.5+mixin.0.8.7.jar"

echo "==> Compiling the Android mixins against the official 26.1.2 renderer classes..."
find "$ROOT/android/patches/26.1.2/src" -name '*.java' -print0 \
  | xargs -0 javac --release 25 -proc:none -encoding UTF-8 -cp "$CP" -d "$CLASSES"

echo "==> Preparing the patched mod JAR..."
cp "$JAR" "$PATCHED"
cp "$ROOT/android/patches/26.1.2/resources/vulkanmod.android.mixins.json" "$MERGE/vulkanmod.android.mixins.json"
cp "$CLASSES"/net/vulkanmod/android/AndroidSwapChain.class "$MERGE/" 2>/dev/null || true
mkdir -p "$MERGE/net/vulkanmod/android/mixin"
cp "$CLASSES"/net/vulkanmod/android/AndroidSwapChain*.class "$MERGE/net/vulkanmod/android/" 
cp "$CLASSES"/net/vulkanmod/android/mixin/*.class "$MERGE/net/vulkanmod/android/mixin/"

python3 - "$JAR" "$MERGE/fabric.mod.json" <<'PY'
import json, pathlib, sys, zipfile
jar = pathlib.Path(sys.argv[1])
with zipfile.ZipFile(jar) as z:
    data = json.loads(z.read("fabric.mod.json"))
mixins = data.setdefault("mixins", [])
name = "vulkanmod.android.mixins.json"
if name not in mixins:
    mixins.append(name)
pathlib.Path(sys.argv[2]).write_text(json.dumps(data, indent=2) + "\n")
PY

zip -q -d "$PATCHED" fabric.mod.json || true
(
  cd "$MERGE"
  zip -q -u "$PATCHED" fabric.mod.json vulkanmod.android.mixins.json
  zip -q -u "$PATCHED" net/vulkanmod/android/AndroidSwapChain*.class
  zip -q -u "$PATCHED" net/vulkanmod/android/mixin/*.class
)

echo "==> Verifying patched archive contents..."
python3 - "$PATCHED" <<'PY'
import json, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    names = set(z.namelist())
    mod = json.loads(z.read("fabric.mod.json"))
    assert "vulkanmod.android.mixins.json" in mod.get("mixins", [])
    required = [
        "net/vulkanmod/android/AndroidSwapChain.class",
        "net/vulkanmod/android/mixin/SwapChainMixin.class",
        "net/vulkanmod/android/mixin/RendererMixin.class",
        "net/vulkanmod/android/mixin/VRenderSystemMixin.class",
        "vulkanmod.android.mixins.json",
    ]
    missing = [name for name in required if name not in names]
    if missing:
        raise SystemExit("Patched JAR is missing: " + ", ".join(missing))
    print("Patched JAR structure verified.")
PY

echo "==> Patch build completed."
echo "NOTE: This intermediate artifact does not yet include ARM64 Android native libraries and is not a complete 26.2 release."
