"""Exercise the recipient's local binary target substitution on a disposable CI checkout."""
import hashlib
from pathlib import Path
import re
import tempfile
import urllib.request
import zipfile

manifest = Path("MPVKit/Package.swift")
source = manifest.read_text()
record = re.search(r'\.binaryTarget\(\s*name: "Libmpv",\s*url: "([^"]+)",\s*checksum: "([0-9a-f]{64})"\s*\)', source)
if not record:
    raise ValueError("Regular Libmpv target is missing")
replacement = manifest.parent / "Replacements"
replacement.mkdir()
with tempfile.TemporaryDirectory() as temp:
    archive = Path(temp) / "mpv.zip"
    urllib.request.urlretrieve(record[1], archive)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != record[2]:
        raise ValueError("Libmpv archive checksum mismatch")
    with zipfile.ZipFile(archive) as package:
        package.extractall(replacement)
framework = replacement / "Libmpv.xcframework"
binary, = (p for p in framework.glob("tvos-arm64*/Libmpv.framework/Libmpv") if "simulator" not in p.parts[-3])
original = binary.read_bytes()
version = b"mpv v0.41.0-dirty"
marker = b"mpv RELINK-TEST!!"
if version not in original or marker in original or len(marker) != len(version):
    raise ValueError("Expected libmpv version string missing")
binary.write_bytes(original.replace(version, marker))
local = '.binaryTarget(name: "Libmpv", path: "Replacements/Libmpv.xcframework")'
manifest.write_text(source[:record.start()] + local + source[record.end():])
