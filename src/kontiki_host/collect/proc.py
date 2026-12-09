# Procfs readings: stat, meminfo, loadavg, uptime, vmstat, diskstats, boot id,
# process counts, and process details.
import logging
import os
from pathlib import Path

_SECTOR_BYTES = 512


def read_proc(proc_path):
    root = Path(proc_path)
    reading = _stat((root / "stat").read_text())
    reading["load1"] = float((root / "loadavg").read_text().split()[0])
    reading.update(_meminfo((root / "meminfo").read_text()))
    reading["uptime_seconds"] = float((root / "uptime").read_text().split()[0])
    reading.update(_vmstat((root / "vmstat").read_text()))
    reading["devices"] = _diskstats((root / "diskstats").read_text())
    boot_id = root / "sys" / "kernel" / "random" / "boot_id"
    reading["boot_id"] = boot_id.read_text().strip()
    reading.update(_process_counts(root))
    return reading


def read_filesystems(paths):
    found = []
    for path in paths:
        try:
            found.append({"path": path, "used_percent": _used_percent(path)})
        except OSError:
            logging.warning("filesystem unreadable path=%s", path)
    return found


def read_process(proc_path, pid):
    return _public_process(_read_process(Path(proc_path) / str(pid)))


def read_zombie_groups(proc_path):
    root = Path(proc_path)
    by_pid = {}
    zombies = []
    for entry in root.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            row = _read_process(entry)
        except FileNotFoundError:
            continue
        by_pid[row["pid"]] = row
        if row["state"] == "Z":
            zombies.append(row)
    totals = {}
    for row in zombies:
        key = (row["ppid"], row["name"])
        totals[key] = totals.get(key, 0) + 1
    groups = []
    for (ppid, name), count in totals.items():
        parent = by_pid.get(ppid)
        groups.append(
            {
                "ppid": ppid,
                "name": name,
                "count": count,
                "parent": None if parent is None else _public_process(parent),
            }
        )
    groups.sort(key=lambda item: (-item["count"], item["ppid"], item["name"]))
    return {"groups": groups}


# -----
# Internal
# -----


def _process_counts(root):
    total = 0
    zombies = 0
    for entry in root.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            row = _read_process(entry)
        except FileNotFoundError:
            continue
        total += 1
        if row["state"] == "Z":
            zombies += 1
    return {"process_count": total, "zombie_count": zombies}


def _read_process(path):
    pid, name, state, ppid = _parse_stat((path / "stat").read_text())
    cmdline = (path / "cmdline").read_bytes().replace(b"\x00", b" ").decode().strip()
    nspid = _nspid((path / "status").read_text(), pid)
    return {
        "pid": pid,
        "ppid": ppid,
        "name": name,
        "state": state,
        "cmdline": cmdline,
        "nspid": nspid,
    }


def _public_process(row):
    return {
        "pid": row["pid"],
        "ppid": row["ppid"],
        "name": row["name"],
        "cmdline": row["cmdline"],
        "nspid": row["nspid"],
    }


def _parse_stat(text):
    left = text.find("(")
    right = text.rfind(")")
    pid = int(text[:left].strip())
    name = text[left + 1 : right]
    rest = text[right + 1 :].split()
    return pid, name, rest[0], int(rest[1])


def _nspid(text, pid):
    for line in text.splitlines():
        if line.startswith("NSpid:"):
            return int(line.split()[-1])
    return pid


def _stat(text):
    cpu_count = 0
    reading = {}
    for line in text.splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0] == "cpu" and len(parts) >= 6:
            numbers = [float(item) for item in parts[1:]]
            idle = numbers[3]
            iowait = numbers[4]
            # guest and guest_nice are already inside user and nice.
            total = sum(numbers[:8]) if len(numbers) >= 8 else sum(numbers)
            reading["cpu_total"] = total
            reading["cpu_idle"] = idle
            reading["cpu_iowait"] = iowait
        elif parts[0].startswith("cpu") and parts[0][3:].isdigit():
            cpu_count += 1
    if cpu_count:
        reading["cpu_count"] = cpu_count
    return reading


def _meminfo(text):
    values = {}
    for line in text.splitlines():
        if ":" not in line:
            continue
        key, raw = line.split(":", 1)
        token = raw.split()
        if not token:
            continue
        amount = int(token[0])
        if len(token) > 1 and token[1] == "kB":
            amount *= 1024
        values[key] = amount
    reading = {}
    if "MemTotal" in values:
        reading["memory_total_bytes"] = values["MemTotal"]
    if "MemAvailable" in values:
        reading["memory_available_bytes"] = values["MemAvailable"]
    if "SwapTotal" in values:
        reading["swap_total_bytes"] = values["SwapTotal"]
    if "SwapFree" in values:
        reading["swap_free_bytes"] = values["SwapFree"]
    return reading


def _vmstat(text):
    values = {}
    for line in text.splitlines():
        parts = line.split()
        if len(parts) >= 2:
            values[parts[0]] = int(parts[1])
    reading = {}
    if "pswpin" in values:
        reading["swap_in_pages"] = values["pswpin"]
    if "pswpout" in values:
        reading["swap_out_pages"] = values["pswpout"]
    return reading


def _diskstats(text):
    devices = []
    for line in text.splitlines():
        parts = line.split()
        if len(parts) < 10:
            continue
        name = parts[2]
        if name.startswith("loop") or name.startswith("ram"):
            continue
        devices.append(
            {
                "name": name,
                "read_bytes": int(parts[5]) * _SECTOR_BYTES,
                "write_bytes": int(parts[9]) * _SECTOR_BYTES,
            }
        )
    return devices


def _used_percent(path):
    usage = os.statvfs(path)
    total = usage.f_blocks * usage.f_frsize
    if total <= 0:
        return 0
    used = (usage.f_blocks - usage.f_bfree) * usage.f_frsize
    return used * 100 / total
