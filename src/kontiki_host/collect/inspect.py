# On-demand filesystem inspection under configured allowlists.
import os
from datetime import datetime, timezone

from kontiki_host.models import (
    BrowseDisabled,
    DiskUsageDisabled,
    NotTextFile,
    PathNotAllowed,
    SensitivePath,
    stamp,
)

DISK_TOP_N = 20
DISK_TOP_MAX_DEPTH = 8
DISK_TOP_MAX_NODES = 5000
READ_FILE_MAX_LINES = 500
SEARCH_MAX_FILES = 200
SEARCH_MAX_MATCHES = 50
SEARCH_MAX_FILE_BYTES = 1_000_000

_SCOPE_DISK_USAGE = "disk_usage"
_SCOPE_BROWSE = "browse"
_SENSITIVE_NAMES = frozenset(
    {
        ".env",
        ".env.local",
        ".env.production",
        ".env.development",
        "id_rsa",
        "id_dsa",
        "id_ecdsa",
        "id_ed25519",
        "credentials",
        "credentials.json",
        "secret",
        "secrets",
    }
)
_SENSITIVE_SUFFIXES = (
    ".pem",
    ".key",
    ".p12",
    ".pfx",
    ".jks",
)


# -----
# Public
# -----


def list_path(path, scope, disk_usage_paths, browse_paths, max_entries):
    roots = _roots_for_scope(scope, disk_usage_paths, browse_paths)
    real = _allowed_real_path(path, roots)
    entries = []
    truncated = False
    with os.scandir(real) as scan:
        names = sorted(scan, key=lambda entry: entry.name)
        for entry in names:
            if len(entries) >= max_entries:
                truncated = True
                break
            info = entry.stat(follow_symlinks=False)
            entries.append(
                {
                    "name": entry.name,
                    "type": _entry_type(entry),
                    "size_bytes": info.st_size,
                    "mtime": _mtime(info.st_mtime),
                }
            )
    return {
        "path": path,
        "scope": scope,
        "entries": entries,
        "truncated": truncated,
    }


def disk_top(path, disk_usage_paths):
    if not disk_usage_paths:
        raise DiskUsageDisabled("Disk usage inspection is disabled.")
    real = _allowed_real_path(path, disk_usage_paths)
    root_dev = os.stat(real).st_dev
    children = []
    nodes = [0]
    with os.scandir(real) as scan:
        for entry in scan:
            child_path = entry.path
            allocated, nodes[0] = _allocated_tree(
                child_path, root_dev, 0, nodes[0]
            )
            children.append(
                {
                    "path": os.path.join(path, entry.name),
                    "allocated_bytes": allocated,
                }
            )
    children.sort(key=lambda row: (-row["allocated_bytes"], row["path"]))
    truncated = len(children) > DISK_TOP_N or nodes[0] >= DISK_TOP_MAX_NODES
    return {
        "path": path,
        "entries": children[:DISK_TOP_N],
        "truncated": truncated,
    }


def read_file(path, browse_paths, start_line, end_line):
    if not browse_paths:
        raise BrowseDisabled("Browse inspection is disabled.")
    real = _allowed_real_path(path, browse_paths)
    if _is_sensitive(real):
        raise SensitivePath("Path is excluded as sensitive.")
    if start_line < 1 or end_line < start_line:
        raise ValueError("Invalid line interval.")
    capped_end = min(end_line, start_line + READ_FILE_MAX_LINES - 1)
    truncated = capped_end < end_line
    lines = []
    with open(real, "rb") as handle:
        sample = handle.read(8192)
        if b"\0" in sample:
            raise NotTextFile("File is not text.")
        try:
            sample.decode("utf-8")
        except UnicodeDecodeError:
            raise NotTextFile("File is not text.")
        handle.seek(0)
        text = handle.read(SEARCH_MAX_FILE_BYTES + 1)
        if b"\0" in text:
            raise NotTextFile("File is not text.")
        try:
            decoded = text.decode("utf-8")
        except UnicodeDecodeError:
            raise NotTextFile("File is not text.")
    if len(text) > SEARCH_MAX_FILE_BYTES:
        truncated = True
        decoded = decoded[:SEARCH_MAX_FILE_BYTES]
    all_lines = decoded.splitlines()
    selected = all_lines[start_line - 1 : capped_end]
    if len(all_lines) >= start_line and len(all_lines) > capped_end:
        truncated = True
    return {
        "path": path,
        "start_line": start_line,
        "end_line": capped_end if selected else start_line - 1,
        "lines": selected,
        "truncated": truncated,
    }


def search(path, browse_paths, pattern):
    if not browse_paths:
        raise BrowseDisabled("Browse inspection is disabled.")
    real = _allowed_real_path(path, browse_paths)
    matches = []
    truncated = False
    files_seen = 0
    root_dev = os.stat(real).st_dev
    for dirpath, dirnames, filenames in os.walk(real, followlinks=False):
        dir_stat = os.stat(dirpath)
        if dir_stat.st_dev != root_dev:
            dirnames[:] = []
            continue
        dirnames.sort()
        filenames.sort()
        kept_dirs = []
        for name in dirnames:
            child = os.path.join(dirpath, name)
            if _is_sensitive(child):
                continue
            child_real = os.path.realpath(child)
            if not _under_any(child_real, browse_paths):
                continue
            kept_dirs.append(name)
        dirnames[:] = kept_dirs
        for name in filenames:
            if len(matches) >= SEARCH_MAX_MATCHES:
                truncated = True
                break
            if files_seen >= SEARCH_MAX_FILES:
                truncated = True
                break
            file_path = os.path.join(dirpath, name)
            if _is_sensitive(file_path):
                continue
            file_real = os.path.realpath(file_path)
            if not _under_any(file_real, browse_paths):
                continue
            files_seen += 1
            if pattern in name:
                rel = _display_path(path, real, file_real)
                matches.append(
                    {"path": rel, "line": 0, "excerpt": name}
                )
                if len(matches) >= SEARCH_MAX_MATCHES:
                    truncated = True
                    break
            file_matches, hit_cap = _search_file(
                file_path, file_real, path, real, pattern
            )
            matches.extend(file_matches)
            if hit_cap or len(matches) >= SEARCH_MAX_MATCHES:
                matches = matches[:SEARCH_MAX_MATCHES]
                truncated = True
                break
        if truncated:
            break
    return {
        "path": path,
        "pattern": pattern,
        "matches": matches,
        "truncated": truncated,
    }


# -----
# Internal
# -----


def _roots_for_scope(scope, disk_usage_paths, browse_paths):
    if scope == _SCOPE_DISK_USAGE:
        if not disk_usage_paths:
            raise DiskUsageDisabled("Disk usage inspection is disabled.")
        return disk_usage_paths
    if scope == _SCOPE_BROWSE:
        if not browse_paths:
            raise BrowseDisabled("Browse inspection is disabled.")
        return browse_paths
    raise ValueError("Unknown list_path scope.")


def _allowed_real_path(path, roots):
    if not path or not os.path.isabs(path):
        raise PathNotAllowed("Path is outside the inspection allowlist.")
    real = os.path.realpath(path)
    if not _under_any(real, roots):
        raise PathNotAllowed("Path is outside the inspection allowlist.")
    if not os.path.lexists(path):
        raise PathNotAllowed("Path is outside the inspection allowlist.")
    again = os.path.realpath(path)
    if again != real or not _under_any(again, roots):
        raise PathNotAllowed("Path is outside the inspection allowlist.")
    return again


def _under_any(real, roots):
    for root in roots:
        root_real = os.path.realpath(root)
        if real == root_real or real.startswith(root_real + os.sep):
            return True
    return False


def _entry_type(entry):
    if entry.is_symlink():
        return "symlink"
    if entry.is_dir(follow_symlinks=False):
        return "dir"
    return "file"


def _mtime(value):
    return stamp(datetime.fromtimestamp(value, tz=timezone.utc))


def _is_sensitive(path):
    name = os.path.basename(path)
    if name in _SENSITIVE_NAMES:
        return True
    if name.startswith(".env."):
        return True
    lower = name.lower()
    for suffix in _SENSITIVE_SUFFIXES:
        if lower.endswith(suffix):
            return True
    return False


def _allocated_bytes(info):
    return int(info.st_blocks) * 512


def _allocated_tree(path, root_dev, depth, nodes):
    nodes += 1
    if nodes > DISK_TOP_MAX_NODES or depth > DISK_TOP_MAX_DEPTH:
        try:
            return _allocated_bytes(os.lstat(path)), nodes
        except FileNotFoundError:
            return 0, nodes
    try:
        info = os.lstat(path)
    except FileNotFoundError:
        return 0, nodes
    if info.st_dev != root_dev:
        return _allocated_bytes(info), nodes
    if os.path.islink(path) or not os.path.isdir(path):
        return _allocated_bytes(info), nodes
    total = 0
    try:
        with os.scandir(path) as scan:
            for entry in scan:
                child_total, nodes = _allocated_tree(
                    entry.path, root_dev, depth + 1, nodes
                )
                total += child_total
                if nodes > DISK_TOP_MAX_NODES:
                    break
    except FileNotFoundError:
        return total, nodes
    return total, nodes


def _display_path(request_path, request_real, file_real):
    if file_real == request_real:
        return request_path
    if file_real.startswith(request_real + os.sep):
        return request_path + file_real[len(request_real) :]
    return file_real


def _search_file(file_path, file_real, request_path, request_real, pattern):
    matches = []
    try:
        info = os.lstat(file_path)
    except FileNotFoundError:
        return matches, False
    if info.st_size > SEARCH_MAX_FILE_BYTES:
        return matches, False
    try:
        with open(file_path, "rb") as handle:
            raw = handle.read(SEARCH_MAX_FILE_BYTES + 1)
    except OSError:
        return matches, False
    if len(raw) > SEARCH_MAX_FILE_BYTES or b"\0" in raw:
        return matches, False
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return matches, False
    display = _display_path(request_path, request_real, file_real)
    for index, line in enumerate(text.splitlines(), start=1):
        if pattern not in line:
            continue
        matches.append({"path": display, "line": index, "excerpt": line})
        if len(matches) >= SEARCH_MAX_MATCHES:
            return matches, True
    return matches, False
