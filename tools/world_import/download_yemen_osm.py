#!/usr/bin/env python3
"""تنزيل لقطة OSM العامة لليمن من Geofabrik. لا يحتوي الملف على بيانات شخصية للمساهمين."""
from __future__ import annotations
import argparse
import hashlib
import json
import sys
import urllib.request
from pathlib import Path

URL = "https://download.geofabrik.de/asia/yemen-latest.osm.pbf"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", default="tools/source_data/yemen-latest.osm.pbf")
    parser.add_argument("--url", default=URL)
    parser.add_argument("--local-file", default="", help="استخدم ملف PBF محلياً بدلاً من تنزيل Geofabrik")
    args = parser.parse_args()
    dest = Path(args.output)
    dest.parent.mkdir(parents=True, exist_ok=True)
    local_source = Path(args.local_file) if args.local_file else None
    request = urllib.request.Request(args.url, headers={"User-Agent": "RashidiYemenLiveWorld/8.0.53 (offline game data importer)"})
    digest = hashlib.sha256()
    total = 0
    temp = dest.with_suffix(dest.suffix + ".part")
    try:
        if local_source is not None:
            if not local_source.is_file():
                raise FileNotFoundError(f"ملف PBF المحلي غير موجود: {local_source}")
            if local_source.resolve() == dest.resolve():
                raise ValueError("ملف الإدخال والإخراج المحليان يجب أن يكونا مختلفين")
            with local_source.open("rb") as source, temp.open("wb") as output:
                while True:
                    block = source.read(1024 * 1024)
                    if not block:
                        break
                    output.write(block)
                    digest.update(block)
                    total += len(block)
            source_label = "OpenStreetMap contributors; bundled user-supplied Yemen PBF"
            source_url = "local-file:" + local_source.name
        else:
            with urllib.request.urlopen(request, timeout=60) as response, temp.open("wb") as output:
                length = response.headers.get("Content-Length")
                expected = int(length) if length and length.isdigit() else None
                while True:
                    block = response.read(1024 * 1024)
                    if not block:
                        break
                    output.write(block)
                    digest.update(block)
                    total += len(block)
                    if expected:
                        print(f"\rDownloaded {total / expected * 100:.1f}%", end="", flush=True)
            source_label = "OpenStreetMap contributors via Geofabrik"
            source_url = args.url
        if total < 1024 * 1024:
            raise RuntimeError(f"الملف أصغر من المتوقع: {total} bytes")
        temp.replace(dest)
        manifest = {
            "source": source_label,
            "url": source_url,
            "downloaded_bytes": total,
            "sha256": digest.hexdigest(),
            "license": "ODbL-1.0",
            "attribution": "© OpenStreetMap contributors",
        }
        dest.with_suffix(dest.suffix + ".manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"\nSaved {dest} ({total:,} bytes)")
        return 0
    except Exception as exc:
        temp.unlink(missing_ok=True)
        print(f"Download failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
