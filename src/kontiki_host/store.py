# SQLite history shared by the host and Docker delegates.
import sqlite3
from pathlib import Path

from kontiki_host.models import number


class Store:
    def __init__(self, path):
        parent = Path(path).parent
        if str(parent) not in ("", "."):
            parent.mkdir(parents=True, exist_ok=True)
        self._conn = sqlite3.connect(path)
        self._conn.row_factory = sqlite3.Row
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.execute("PRAGMA busy_timeout=5000")
        self._schema()

    def close(self):
        self._conn.close()

    def purge(self, cutoff):
        for table in (
            "host_sample",
            "host_point",
            "host_restart",
            "docker_sample",
            "docker_event",
        ):
            self._conn.execute("DELETE FROM %s WHERE at < ?" % table, (cutoff,))
        self._conn.commit()

    def add_host_sample(self, at, hostname, boot_id, uptime, cpu_count, memory, swap):
        self._conn.execute(
            """
            INSERT INTO host_sample (
                at, hostname, boot_id, uptime_seconds, cpu_count,
                memory_total_bytes, swap_total_bytes
            ) VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (at, hostname, boot_id, uptime, cpu_count, memory, swap),
        )
        self._conn.commit()

    def add_host_points(self, at, points):
        self._conn.executemany(
            """
            INSERT INTO host_point (at, metric, subject, value)
            VALUES (?, ?, ?, ?)
            """,
            [(at, metric, subject, value) for metric, subject, value in points],
        )
        self._conn.commit()

    def add_restart(self, at, boot_id):
        self._conn.execute(
            "INSERT INTO host_restart (at, boot_id) VALUES (?, ?)",
            (at, boot_id),
        )
        self._conn.commit()

    def oldest_host(self):
        row = self._conn.execute("SELECT MIN(at) AS at FROM host_sample").fetchone()
        return row["at"]

    def latest_host_sample(self):
        return self._conn.execute(
            "SELECT * FROM host_sample ORDER BY at DESC LIMIT 1"
        ).fetchone()

    def host_points(self, metric, subject, since, until):
        rows = self._conn.execute(
            """
            SELECT at, value FROM host_point
            WHERE metric = ? AND subject = ? AND at >= ? AND at < ?
            ORDER BY at
            """,
            (metric, subject, since, until),
        ).fetchall()
        return [(row["at"], number(row["value"])) for row in rows]

    def host_subjects(self, metrics, since, until):
        marks = ", ".join("?" for _ in metrics)
        rows = self._conn.execute(
            """
            SELECT DISTINCT subject FROM host_point
            WHERE metric IN (%s) AND at >= ? AND at < ?
            ORDER BY subject
            """
            % marks,
            (*metrics, since, until),
        ).fetchall()
        return [row["subject"] for row in rows]

    def restarts(self, since, until):
        rows = self._conn.execute(
            """
            SELECT boot_id, at FROM host_restart
            WHERE at >= ? AND at < ?
            ORDER BY at
            """,
            (since, until),
        ).fetchall()
        return [{"boot_id": row["boot_id"], "at": row["at"]} for row in rows]

    def add_docker_sample(self, at, row):
        self._conn.execute(
            """
            INSERT INTO docker_sample (
                at, container_id, name, image, image_id,
                cpu_limit, memory_limit, cpu_percent, memory_bytes
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                at,
                row["id"],
                row["name"],
                row["image"],
                row["image_id"],
                row["cpu_limit"],
                row["memory_limit"],
                row["cpu_percent"],
                row["memory_bytes"],
            ),
        )
        self._conn.commit()

    def oldest_docker(self):
        row = self._conn.execute(
            """
            SELECT MIN(at) AS at FROM (
                SELECT at FROM docker_sample
                UNION ALL
                SELECT at FROM docker_event
            )
            """
        ).fetchone()
        return row["at"]

    def latest_docker_at(self):
        row = self._conn.execute("SELECT MAX(at) AS at FROM docker_sample").fetchone()
        return row["at"]

    def latest_docker_usage(self):
        rows = self._conn.execute(
            """
            SELECT s.container_id, s.cpu_percent, s.memory_bytes
            FROM docker_sample s
            JOIN (
                SELECT container_id, MAX(at) AS at
                FROM docker_sample
                GROUP BY container_id
            ) latest
              ON latest.container_id = s.container_id AND latest.at = s.at
            """
        ).fetchall()
        return {
            row["container_id"]: {
                "cpu_percent": number(row["cpu_percent"]),
                "memory_bytes": number(row["memory_bytes"]),
            }
            for row in rows
        }

    def docker_ids(self, since, until):
        rows = self._conn.execute(
            """
            SELECT DISTINCT container_id FROM docker_sample
            WHERE at >= ? AND at < ?
            ORDER BY container_id
            """,
            (since, until),
        ).fetchall()
        return [row["container_id"] for row in rows]

    def docker_samples(self, container_id, since, until):
        return self._conn.execute(
            """
            SELECT at, name, image, image_id, cpu_limit, memory_limit,
                   cpu_percent, memory_bytes
            FROM docker_sample
            WHERE container_id = ? AND at >= ? AND at < ?
            ORDER BY at
            """,
            (container_id, since, until),
        ).fetchall()

    def add_docker_event(self, event):
        cursor = self._conn.execute(
            """
            INSERT OR IGNORE INTO docker_event (
                at, type, container_id, name, image, image_id,
                exit_code, oom, health
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                event["at"],
                event["type"],
                event["id"],
                event["name"],
                event["image"],
                event["image_id"],
                event.get("exit_code"),
                _oom_value(event),
                event.get("health"),
            ),
        )
        self._conn.commit()
        return cursor.rowcount == 1

    def latest_docker_event_at(self):
        row = self._conn.execute("SELECT MAX(at) AS at FROM docker_event").fetchone()
        return row["at"]

    def docker_events(self, since, until):
        rows = self._conn.execute(
            """
            SELECT at, type, container_id, name, image, image_id,
                   exit_code, oom, health
            FROM docker_event
            WHERE at >= ? AND at < ?
            ORDER BY at, container_id
            """,
            (since, until),
        ).fetchall()
        return [_event_row(row) for row in rows]

    # -----
    # Internal
    # -----

    def _schema(self):
        self._conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS host_sample (
                at TEXT PRIMARY KEY,
                hostname TEXT,
                boot_id TEXT,
                uptime_seconds REAL,
                cpu_count INTEGER,
                memory_total_bytes INTEGER,
                swap_total_bytes INTEGER
            );
            CREATE TABLE IF NOT EXISTS host_point (
                at TEXT,
                metric TEXT,
                subject TEXT,
                value REAL,
                PRIMARY KEY (at, metric, subject)
            );
            CREATE TABLE IF NOT EXISTS host_restart (
                at TEXT,
                boot_id TEXT,
                PRIMARY KEY (at, boot_id)
            );
            CREATE TABLE IF NOT EXISTS docker_sample (
                at TEXT,
                container_id TEXT,
                name TEXT,
                image TEXT,
                image_id TEXT,
                cpu_limit REAL,
                memory_limit INTEGER,
                cpu_percent REAL,
                memory_bytes INTEGER,
                PRIMARY KEY (at, container_id)
            );
            CREATE TABLE IF NOT EXISTS docker_event (
                at TEXT,
                type TEXT,
                container_id TEXT,
                name TEXT,
                image TEXT,
                image_id TEXT,
                exit_code INTEGER,
                oom INTEGER,
                health TEXT,
                PRIMARY KEY (at, type, container_id)
            );
            """
        )
        self._conn.commit()


def _oom_value(event):
    if "oom" not in event:
        return None
    if event["oom"]:
        return 1
    return 0


def _event_row(row):
    event = {
        "at": row["at"],
        "type": row["type"],
        "id": row["container_id"],
        "name": row["name"],
        "image": row["image"],
        "image_id": row["image_id"],
    }
    if row["exit_code"] is not None:
        event["exit_code"] = row["exit_code"]
    if row["oom"] is not None:
        event["oom"] = bool(row["oom"])
    if row["health"] is not None:
        event["health"] = row["health"]
    return event
