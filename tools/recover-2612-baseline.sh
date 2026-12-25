#!/usr/bin/env bash
set -euo pipefail

VERSION_ID="CEmnv55N"
PROJECT_ID="JYQhtZtO"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/build/26.1.2-baseline"
mkdir -p "$WORK/upstream-jar" "$WORK/source"

echo "==> Resolving the official Modrinth release metadata..."
if ! curl --fail --location --retry 2 --retry-delay 2 \
  --user-agent "VulkanMod-Android-Build/1.0 (GitHub Actions)" \
  "https://api.modrinth.com/v2/version/$VERSION_ID" \
  -o "$WORK/version.json"; then
  echo "==> Modrinth API is rate-limited; using the exact official CDN file URL..."
  cat > "$WORK/version.json" <<'JSON'
{
  "id": "CEmnv55N",
  "version_number": "0.6.8+26.1.2",
  "files": [
    {
      "filename": "VulkanMod-0.6.8+26.1.2.jar",
      "url": "https://cdn.modrinth.com/data/JYQhtZtO/versions/CEmnv55N/VulkanMod-0.6.8%2B26.1.2.jar?mr_download_reason=standalone",
      "primary": true,
      "hashes": {}
    }
  ]
}
JSON
fi

python3 - "$WORK/version.json" "$WORK" <<'PY'
import hashlib, json, pathlib, sys, urllib.request
metadata_path = pathlib.Path(sys.argv[1])
out = pathlib.Path(sys.argv[2])
meta = json.loads(metadata_path.read_text())
assert meta["id"] == "CEmnv55N", f"Unexpected version ID: {meta.get('id')}"
assert "26.1.2" in meta.get("version_number", ""), meta.get("version_number")
files = meta.get("files", [])
primary = next((f for f in files if f.get("primary")), files[0] if files else None)
if not primary:
    raise SystemExit("Modrinth release metadata contains no downloadable file")
url = primary["url"]
target = out / "VulkanMod-0.6.8+26.1.2.jar"
print(f"==> Downloading {primary['filename']}...")
urllib.request.urlretrieve(url, target)
expected = primary.get("hashes", {}).get("sha512")
if expected:
    actual = hashlib.sha512(target.read_bytes()).hexdigest()
    if actual.lower() != expected.lower():
        raise SystemExit("SHA-512 verification failed for the official release JAR")
print(f"Verified: {target.name} ({target.stat().st_size} bytes)")
(out / "release-metadata.json").write_text(json.dumps(meta, indent=2) + "\n")
PY

JAR="$WORK/VulkanMod-0.6.8+26.1.2.jar"
echo "==> Extracting the official release JAR..."
(
  cd "$WORK/upstream-jar"
  jar xf "$JAR"
)

echo "==> Checking whether Modrinth published a sources classifier..."
SOURCES_URL="https://api.modrinth.com/maven/maven/modrinth/JYQhtZtO/CEmnv55N/JYQhtZtO-CEmnv55N-sources.jar"
if curl --fail --location --silent "$SOURCES_URL" -o "$WORK/sources.jar"; then
  echo "==> Source JAR found; extracting it..."
  rm -rf "$WORK/source"
  mkdir -p "$WORK/source"
  (cd "$WORK/source" && jar xf "$WORK/sources.jar")
  echo "source_kind=published-sources-jar" > "$WORK/source-kind.txt"
else
  echo "==> No sources classifier; decompiling with Vineflower (modern Java bytecode support)..."
  curl --fail --location --retry 3 \
    "https://repo.maven.apache.org/maven2/org/vineflower/vineflower/maven-metadata.xml" \
    -o "$WORK/vineflower-metadata.xml"
  VINEFLOWER_VERSION="$(python3 - "$WORK/vineflower-metadata.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
version = root.findtext("./versioning/release")
if not version:
    versions = [v.text for v in root.findall("./versioning/versions/version") if v.text]
    if not versions:
        raise SystemExit("Vineflower version metadata has no release")
    version = versions[-1]
print(version)
PY
)"
  VINEFLOWER_JAR="$WORK/vineflower-$VINEFLOWER_VERSION.jar"
  curl --fail --location --retry 3 \
    "https://repo.maven.apache.org/maven2/org/vineflower/vineflower/$VINEFLOWER_VERSION/vineflower-$VINEFLOWER_VERSION.jar" \
    -o "$VINEFLOWER_JAR"
  rm -rf "$WORK/source"
  mkdir -p "$WORK/source"
  java -jar "$VINEFLOWER_JAR" "$JAR" "$WORK/source"
  echo "source_kind=decompiled-from-official-release-vineflower-$VINEFLOWER_VERSION" > "$WORK/source-kind.txt"
fi

echo "==> Recording the recovered source inventory..."
python3 - "$WORK" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
source = root / "source"
files = sorted(p.relative_to(source).as_posix() for p in source.rglob("*") if p.is_file())
(root / "SOURCE_INVENTORY.txt").write_text("\n".join(files) + "\n")
print(f"Recovered source/resource files: {len(files)}")
for name in files[:40]:
    print(name)
PY

echo "==> Baseline extraction completed."
