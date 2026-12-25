#!/usr/bin/env bash
set -euo pipefail

PACK_VERSION_ID="cs6fz9qO"
PACK_URL="https://cdn.modrinth.com/data/IJyTMHoI/versions/cs6fz9qO/Vulkan.26.2.v2.2.mrpack"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/build/26.2-baseline"
mkdir -p "$WORK/upstream-jar" "$WORK/source"

echo "==> Downloading the Modrinth pack that contains the 26.2_dev3 build..."
curl --fail --location --retry 3 --retry-delay 2 "$PACK_URL" -o "$WORK/vulkan-26.2-pack.mrpack"
unzip -p "$WORK/vulkan-26.2-pack.mrpack" modrinth.index.json > "$WORK/modrinth.index.json"

python3 - "$WORK" <<'PY'
import hashlib, json, pathlib, sys, urllib.request
work = pathlib.Path(sys.argv[1])
index = json.loads((work / "modrinth.index.json").read_text())
matches = [
    f for f in index.get("files", [])
    if "vulkanmod" in pathlib.PurePosixPath(f.get("path", "")).name.lower()
]
if len(matches) != 1:
    print("Modrinth index metadata:", json.dumps({k: index.get(k) for k in ("name", "versionId", "dependencies", "overrides")}, indent=2))
    print("Indexed files:")
    for item in index.get("files", []):
        print(item.get("path"))
    raise SystemExit(f"Expected exactly one VulkanMod jar entry, found {len(matches)}")
if not pathlib.PurePosixPath(matches[0].get("path", "")).name.lower().endswith(".jar"):
    raise SystemExit(f"Matched a non-JAR entry: {matches[0].get('path')}")
entry = matches[0]
downloads = entry.get("downloads", [])
if not downloads:
    raise SystemExit("The modpack index contains no download URL for the VulkanMod jar")
target = work / "VulkanMod-0.6.9-dev.3+26.2.jar"
last_error = None
for url in downloads:
    try:
        print(f"==> Downloading {entry['path']} from the pack index...")
        urllib.request.urlretrieve(url, target)
        last_error = None
        break
    except Exception as exc:
        last_error = exc
if last_error:
    raise SystemExit(f"Could not download the VulkanMod 26.2_dev3 jar: {last_error}")
hashes = entry.get("hashes", {})
for algorithm in ("sha512", "sha1"):
    expected = hashes.get(algorithm)
    if expected:
        actual = hashlib.new(algorithm, target.read_bytes()).hexdigest()
        if actual.lower() != expected.lower():
            raise SystemExit(f"{algorithm.upper()} verification failed")
        print(f"{algorithm.upper()} verified")
print(f"Recovered: {target.name} ({target.stat().st_size} bytes)")
(work / "pack-entry.json").write_text(json.dumps(entry, indent=2) + "\n")
PY

JAR="$WORK/VulkanMod-0.6.9-dev.3+26.2.jar"
echo "==> Extracting the exact 26.2_dev3 JAR..."
(cd "$WORK/upstream-jar" && jar xf "$JAR")

echo "==> Decompiling the official 26.2_dev3 JAR..."
CFR_VERSION="0.152"
CFR_JAR="$WORK/cfr-$CFR_VERSION.jar"
curl --fail --location --retry 3 \
  "https://repo.maven.apache.org/maven2/org/benf/cfr/$CFR_VERSION/cfr-$CFR_VERSION.jar" \
  -o "$CFR_JAR"
java -jar "$CFR_JAR" "$JAR" --outputdir "$WORK/source" --silent true

python3 - "$WORK" <<'PY'
import pathlib, sys
work = pathlib.Path(sys.argv[1])
source = work / "source"
files = sorted(p.relative_to(source).as_posix() for p in source.rglob("*") if p.is_file())
(work / "SOURCE_INVENTORY.txt").write_text("\n".join(files) + "\n")
print(f"Decompiled files: {len(files)}")
for name in files[:60]:
    print(name)
PY

echo "==> 26.2_dev3 baseline recovery completed."
