#!/usr/bin/env python3
"""Download GeoBoundaries Yemen ADM2 metadata and GeoJSON for district outlines."""
from __future__ import annotations
import argparse
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

API_URL = "https://www.geoboundaries.org/api/current/gbOpen/YEM/ADM2/"
USER_AGENT = "RashidiYemenOpenWorld/8.0.53 (regional open-data importer)"


def fetch(url: str, timeout: int = 180) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json, application/geo+json, */*"})
    last_error: Exception | None = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                if response.status != 200:
                    raise RuntimeError(f"HTTP {response.status} for {url}")
                payload = response.read()
                if not payload:
                    raise RuntimeError(f"Empty response from {url}")
                return payload
        except (urllib.error.URLError, TimeoutError, RuntimeError) as exc:
            last_error = exc
            if attempt < 2:
                time.sleep(2 ** attempt)
    raise RuntimeError(f"Failed to download {url}: {last_error}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", default="tools/source_data/yemen_adm2.geojson")
    parser.add_argument("--api-url", default=API_URL)
    args = parser.parse_args()

    destination = Path(args.output)
    destination.parent.mkdir(parents=True, exist_ok=True)
    try:
        metadata_bytes = fetch(args.api_url)
        metadata = json.loads(metadata_bytes.decode("utf-8-sig"))
        if not isinstance(metadata, dict):
            raise ValueError("GeoBoundaries metadata root is not an object")
        download_url = str(metadata.get("gjDownloadURL", "")).strip()
        if not download_url.startswith("https://"):
            raise ValueError("GeoBoundaries metadata lacks a secure gjDownloadURL")
        boundary_license = str(metadata.get("boundaryLicense", "")).strip()
        if not boundary_license:
            raise ValueError("GeoBoundaries metadata does not declare boundaryLicense; refusing to guess a license")
        geojson_bytes = fetch(download_url, timeout=300)
        document = json.loads(geojson_bytes.decode("utf-8-sig"))
        features = document.get("features") if isinstance(document, dict) else None
        if not isinstance(features, list) or len(features) < 300:
            raise ValueError(f"ADM2 GeoJSON is incomplete: received {len(features) if isinstance(features, list) else 'no'} features; expected at least 300")
        destination.write_bytes(geojson_bytes)
        manifest = {
            "dataset": "geoBoundaries Yemen ADM2",
            "api_url": args.api_url,
            "download_url": download_url,
            "boundary_year": metadata.get("boundaryYear"),
            "boundary_source": metadata.get("boundarySource"),
            "license": boundary_license,
            "feature_count": len(features),
            "output": str(destination),
        }
        destination.with_suffix(destination.suffix + ".manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(json.dumps(manifest, ensure_ascii=False, indent=2))
        return 0
    except Exception as exc:
        destination.unlink(missing_ok=True)
        print(f"District boundary download failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
