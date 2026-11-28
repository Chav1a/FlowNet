"""Collect the exact source snapshots named in the MPVKit input list for release review.

Each gzip archive is made from the verified Git commit. Gitlinks are recorded with
their paths and commits. Use the input manifest and the upstream build recipes
when preparing the corresponding source distribution.
"""
import csv
import shutil
import tarfile
import tomllib
import urllib.request
import hashlib
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile


def git(directory, *args):
    return subprocess.check_output(["git", "-C", str(directory), *args], text=True).strip()


def verified_download(work, bundle, hashes, url, name, digest):
    local = work / name
    with urllib.request.urlopen(url, timeout=120) as response, local.open("wb") as output:
        shutil.copyfileobj(response, output)
    with local.open("rb") as handle:
        if hashlib.file_digest(handle, "sha256").hexdigest() != digest:
            raise ValueError(f"Source download checksum mismatch for {name}")
    bundle.write(local, name)
    hashes.append(f"{digest}  {name}")
    return local


def registry_sources(work, bundle, hashes, lock, seen):
    for package in tomllib.loads(lock.decode())["package"]:
        if "source" not in package:
            continue
        if package["source"] != "registry+https://github.com/rust-lang/crates.io-index":
            raise ValueError(f"Review source for {package['name']}")
        crate = package["name"]
        name = f"{crate}-{package['version']}.crate"
        if name in seen:
            if seen[name] != package["checksum"]:
                raise ValueError(f"Inconsistent checksum for {name}")
            continue
        seen[name] = package["checksum"]
        url = f"https://static.crates.io/crates/{crate}/{name}"
        verified_download(work, bundle, hashes, url, name, package["checksum"]).unlink()


def assemble(destination):
    manifest = Path(__file__).with_name("mpvkit-source-inputs.tsv")
    with manifest.open(encoding="utf-8", newline="") as handle:
        inputs = list(csv.DictReader(handle, delimiter="\t"))
    with tempfile.TemporaryDirectory(dir=destination.parent) as scratch:
        work = Path(scratch)
        result = work / "sources.zip"
        hashes = []
        crates = {}
        links = []
        with zipfile.ZipFile(result, "w") as bundle:
            bundle.write(manifest, "inputs.tsv")
            for row in inputs:
                repo, sha = row["repository"], row["commit"]
                if not repo.startswith("https://") or not re.fullmatch("[0-9a-f]{40}", sha):
                    raise ValueError("Invalid source input")
                name = repo.rstrip("/").rsplit("/", 1)[1].removesuffix(".git")
                filename = f"{name}-{sha}.tar.gz"
                print(f"Collecting {name} at {sha}", flush=True)
                with tempfile.TemporaryDirectory(dir=work) as checkout:
                    git(checkout, "init", "--bare", "--quiet")
                    git(checkout, "fetch", "--quiet", "--depth=1", "--no-tags", repo, sha)
                    if git(checkout, "rev-parse", "FETCH_HEAD^{commit}") != sha:
                        raise ValueError(f"Source revision mismatch for {name}")
                    for entry in git(checkout, "ls-tree", "-r", sha).splitlines():
                        if entry.startswith("160000 commit "):
                            links.append(f"{filename}\t{entry[14:]}")
                    archive = work / filename
                    git(checkout, "archive", "--format=tar.gz", f"--prefix={name}/",
                        f"--output={archive}", sha)
                    with archive.open("rb") as handle:
                        hashes.append(hashlib.file_digest(handle, "sha256").hexdigest() + "  " + filename)
                    bundle.write(archive, filename)
                    if repo == "https://github.com/quietvoid/dovi_tool":
                        with tarfile.open(archive) as sources:
                            lock = sources.extractfile(f"{name}/dolby_vision/Cargo.lock").read()
                        registry_sources(work, bundle, hashes, lock, crates)
                    archive.unlink()
            # The Libdovi helper compiled the Rust standard library from source using
            # nightly on 2025-12-22. The dated channel was published before the archive.
            rust_name = "rust-src-nightly-2025-12-22.tar.xz"
            rust = verified_download(work, bundle, hashes,
                                     "https://static.rust-lang.org/dist/2025-12-22/rust-src-nightly.tar.xz",
                                     rust_name, "548d78b43e5cab86a793267ffe756b99737d7f0397acf1181acc7d939b34d2a7")
            with tarfile.open(rust) as sources:
                lock_path, = (member for member in sources if member.name.endswith("/library/Cargo.lock"))
                lock = sources.extractfile(lock_path).read()
            registry_sources(work, bundle, hashes, lock, crates)
            bundle.writestr("SHA256SUMS", "\n".join(hashes) + "\n")
            bundle.writestr("gitlinks.tsv", "\n".join(links) + "\n")
        with zipfile.ZipFile(result) as bundle:
            if bundle.testzip() is not None:
                raise ValueError("Source archive integrity failure")
        result.replace(destination)


if __name__ == "__main__":
    assemble(Path(sys.argv[1]).resolve())
