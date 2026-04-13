#!/usr/bin/env python3

from __future__ import annotations

import argparse
import asyncio
import shutil
from pathlib import Path

from rattler import Channel, SparseRepoData, VirtualPackage, install, solve


def exact_package_record(package_path: Path) -> object:
    repodata_path = package_path.parent / "repodata.json"
    sparse_repodata = SparseRepoData(
        Channel(package_path.parent.parent.as_uri()), "linux-64", repodata_path
    )

    try:
        for record in sparse_repodata.load_all_records():
            if record.file_name == package_path.name:
                return record
    finally:
        sparse_repodata.close()

    raise RuntimeError(f"unable to locate {package_path.name} in {repodata_path}")


def invalidate_cached_package(cache_dir: Path, package_path: Path) -> None:
    package_stem = package_path.name.removesuffix(".conda").removesuffix(".tar.bz2")
    cached_package_dir = cache_dir / package_stem

    if cached_package_dir.exists():
        shutil.rmtree(cached_package_dir)


async def stage_prefix(
    target_prefix: Path,
    cache_dir: Path,
    package_path: Path,
    package_name: str,
    local_channel: str,
) -> None:
    pinned_record = exact_package_record(package_path)
    invalidate_cached_package(cache_dir, package_path)

    records = await solve(
        sources=[local_channel, "conda-forge"],
        specs=[package_name],
        pinned_packages=[pinned_record],
        virtual_packages=VirtualPackage.detect(),
    )

    await install(
        records=records,
        target_prefix=target_prefix,
        cache_dir=cache_dir,
        show_progress=True,
    )


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Install the newest built app package into a target prefix.",
    )
    parser.add_argument("target_prefix")
    parser.add_argument("cache_dir")
    parser.add_argument("package_path")
    parser.add_argument("package_name")
    parser.add_argument("local_channel")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    target_prefix = Path(args.target_prefix)
    cache_dir = Path(args.cache_dir)
    package_path = Path(args.package_path)

    target_prefix.parent.mkdir(parents=True, exist_ok=True)
    cache_dir.mkdir(parents=True, exist_ok=True)

    if target_prefix.is_symlink():
        target_prefix.unlink()
    elif target_prefix.exists():
        shutil.rmtree(target_prefix)

    asyncio.run(
        stage_prefix(
            target_prefix=target_prefix,
            cache_dir=cache_dir,
            package_path=package_path,
            package_name=args.package_name,
            local_channel=args.local_channel,
        )
    )


if __name__ == "__main__":
    main()
