# Materialize a filesystem tree for kontiki-host inspection RPCs.
import base64
import os
import shutil
from pathlib import Path


def write_filesystem_tree(root, entries):
    root = Path(root)
    if root.exists():
        shutil.rmtree(root)
    root.mkdir(parents=True)
    rows = sorted(entries, key=lambda row: row["path"].count(os.sep))
    for row in rows:
        path = root / row["path"]
        kind = row["type"]
        if kind == "dir":
            path.mkdir(parents=True, exist_ok=True)
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        if kind == "symlink":
            if path.exists() or path.is_symlink():
                path.unlink()
            os.symlink(row["target"], path)
            continue
        if kind != "file":
            raise ValueError("Unknown filesystem entry type: %s" % kind)
        _write_file(path, row)


# -----
# Internal
# -----


def _write_file(path, row):
    if "content_base64" in row:
        path.write_bytes(base64.b64decode(row["content_base64"]))
        return
    if "content" in row and row["content"] is not None:
        path.write_text(row["content"])
        size = row.get("allocated_bytes")
        current = path.stat().st_size
        if size is not None and current < size:
            with path.open("ab") as handle:
                handle.write(b"x" * (size - current))
        return
    size = row.get("allocated_bytes") or 0
    with path.open("wb") as handle:
        handle.write(b"x" * size)
