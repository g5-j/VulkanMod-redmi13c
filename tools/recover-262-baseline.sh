#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="JYQhtZtO"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/build/26.2-baseline"
mkdir -p "$WORK"

echo "==> Querying the official VulkanMod project for any public 26.2 builds..."
curl --fail --location --retry 3 \
  "https://api.modrinth.com/v2/project/$PROJECT_ID/version" \
  -o "$WORK/project-versions.json"

python3 - "$WORK" <<'PY'
import hashlib, json, pathlib, sys, urllib.request
work = pathlib.Path(sys.argv[1])
versions = json.loads((work / "project-versions.json").read_text())
matches = [
    v for v in versions
    if "26.2" in v.get("version_number", "").lower()
    or "dev3" in v.get("version_number", "").lower()
]
print("Public project versions matching 26.2/dev3:")
for v in matches:
    print(f"- {v.get('version_number')} [{v.get('id')}] game_versions={v.get('game_versions')}")
if not matches:
    print("No public 26.2/dev3 version is listed by the official Modrinth project API.")
    (work / "source-kind.txt").write_text("not-found-in-public-modrinth-project-versions\n")
    raise SystemExit(0)

preferred = next(
    (v for v in matches if "0.6.9-dev.3+26.2" in v.get("version_number", "")),
    matches[0]
)
files = preferred.get("files", [])
primary = next((f for f in files if f.get("primary")), files[0] if files else None)
if not primary:
    raise SystemExit(f"Version {preferred.get('version_number')} has no downloadable file")
target = work / primary.get("filename", "VulkanMod-26.2.jar")
print(f"Downloading official build: {preferred.get('version_number')} ({primary['url']})")
urllib.request.urlretrieve(primary["url"], target)
hashes = primary.get("hashes", {})
for algorithm in ("sha512", "sha1"):
    expected = hashes.get(algorithm)
    if expected:
        actual = hashlib.new(algorithm, target.read_bytes()).hexdigest()
        if actual.lower() != expected.lower():
            raise SystemExit(f"{algorithm.upper()} verification failed")
(work / "selected-version.json").write_text(json.dumps(preferred, indent=2) + "\n")
(work / "source-kind.txt").write_text("official-modrinth-26.2-build\n")
print(f"Verified {target.name}: {target.stat().st_size} bytes")
PY

if [ -f "$WORK/source-kind.txt" ] && grep -q '^official-modrinth-26.2-build' "$WORK/source-kind.txt"; then
  JAR="$(find "$WORK" -maxdepth 1 -type f -name '*.jar' | head -n1)"
  mkdir -p "$WORK/upstream-jar" "$WORK/source"
  (cd "$WORK/upstream-jar" && jar xf "$JAR")
  curl --fail --location --retry 3 \
    "https://repo.maven.apache.org/maven2/org/vineflower/vineflower/maven-metadata.xml" \
    -o "$WORK/vineflower-metadata.xml"
  VERSION="$(python3 - "$WORK/vineflower-metadata.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
v = root.findtext("./versioning/release")
if not v:
    raise SystemExit("Vineflower release version not found")
print(v)
PY
)"
  VF="$WORK/vineflower-$VERSION.jar"
  curl --fail --location --retry 3 \
    "https://repo.maven.apache.org/maven2/org/vineflower/vineflower/$VERSION/vineflower-$VERSION.jar" \
    -o "$VF"
  java -jar "$VF" "$JAR" "$WORK/source"
  find "$WORK/source" -type f | sort > "$WORK/SOURCE_INVENTORY.txt"
fi

echo "==> Official 26.2 version lookup finished."
