# Numeric PID directories under a proc_path for kontiki-host process RPCs.
import shutil
from pathlib import Path


def write_host_processes(proc_path, processes):
    root = Path(proc_path)
    root.mkdir(parents=True, exist_ok=True)
    for entry in list(root.iterdir()):
        if entry.name.isdigit():
            shutil.rmtree(entry)
    for row in processes:
        _write_process(root, row)


# -----
# Internal
# -----


def _write_process(root, row):
    path = root / str(row["pid"])
    path.mkdir()
    (path / "stat").write_text(
        "%s (%s) %s %s 0 0 0 0 0 0 0 0 0 0 0 0 0 0\n"
        % (row["pid"], row["name"], row["state"], row["ppid"])
    )
    cmdline = row.get("cmdline") or ""
    if cmdline:
        payload = cmdline.replace(" ", "\x00").encode() + b"\x00"
    else:
        payload = b""
    (path / "cmdline").write_bytes(payload)
    nspid = " ".join(str(item) for item in row["nspid"])
    (path / "status").write_text("Name:\t%s\nNSpid:\t%s\n" % (row["name"], nspid))
