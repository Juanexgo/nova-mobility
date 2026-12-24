#!/usr/bin/env python3
"""Consistent, integrity-checked backup of the local SQLite databases.

Uses SQLite's online backup API (safe while the API is running), copies no
WAL/SHM side files, verifies PRAGMA integrity_check on every copy, records a
SHA-256 manifest and never leaves the machine.
"""
import argparse
import hashlib
import json
import sqlite3
import time
from pathlib import Path


def backup_database(source: Path, destination: Path) -> dict:
    destination.parent.mkdir(parents=True, exist_ok=True)
    src = sqlite3.connect(str(source))
    dst = sqlite3.connect(str(destination))
    try:
        src.execute("PRAGMA busy_timeout=5000")
        src.backup(dst)
        integrity = dst.execute("PRAGMA integrity_check").fetchone()[0]
        tables = [
            row[0]
            for row in dst.execute(
                "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
            )
        ]
        rows = sum(
            dst.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0]
            for table in tables
        )
    finally:
        dst.close()
        src.close()
    if integrity != "ok":
        destination.unlink(missing_ok=True)
        raise SystemExit(f"Integridad inválida en la copia de {source}: {integrity}")
    return {
        "source": str(source),
        "backup": str(destination),
        "bytes": destination.stat().st_size,
        "sha256": hashlib.sha256(destination.read_bytes()).hexdigest(),
        "integrity": integrity,
        "tables": len(tables),
        "rows": rows,
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", default="work", help="Directorio con bases .sqlite (por defecto work/)")
    parser.add_argument("--destination", default="backups", help="Directorio de destino (por defecto backups/)")
    args = parser.parse_args(argv)
    source = Path(args.source)
    destination = Path(args.destination)
    if not source.is_dir():
        print(f"No existe el directorio de origen: {source}")
        return 1
    databases = sorted(path for path in source.rglob("*.sqlite") if path.is_file())
    if not databases:
        print(f"No se encontraron bases SQLite en {source}.")
        return 1
    target = destination / time.strftime("%Y%m%d-%H%M%S")
    manifest = {
        "createdAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "source": str(source.resolve()),
        "databases": [backup_database(path, target / path.relative_to(source)) for path in databases],
    }
    (target / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print(f"Copia creada en {target}: {len(manifest['databases'])} bases, integridad verificada.")
    print("Restaurar: detén la API, copia cada archivo a su ruta de origen y vuelve a iniciarla.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
