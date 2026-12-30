# Window and series shapes shared by the host and Docker readings.
from datetime import datetime, timezone

MAX_SERIES_POINTS = 300


class HostDisabled(Exception):
    code = "HOST_DISABLED"


class DockerDisabled(Exception):
    code = "DOCKER_DISABLED"


class DockerUnavailable(Exception):
    code = "DOCKER_UNAVAILABLE"


class WindowTooWide(Exception):
    code = "WINDOW_TOO_WIDE"


class NaiveTimestamp(Exception):
    code = "NAIVE_TIMESTAMP"


class UnknownMetric(Exception):
    code = "UNKNOWN_METRIC"


class SubjectRequired(Exception):
    code = "SUBJECT_REQUIRED"


class ProcessNotFound(Exception):
    code = "PROCESS_NOT_FOUND"


class ContainerNotFound(Exception):
    code = "CONTAINER_NOT_FOUND"


class DiskUsageDisabled(Exception):
    code = "DISK_USAGE_DISABLED"


class BrowseDisabled(Exception):
    code = "BROWSE_DISABLED"


class PathNotAllowed(Exception):
    code = "PATH_NOT_ALLOWED"


class SensitivePath(Exception):
    code = "SENSITIVE_PATH"


class NotTextFile(Exception):
    code = "NOT_TEXT_FILE"


# -----
# Window
# -----


def resolve_window(since, until, retained_from, interval, now, cap):
    since_at = _parse(since)
    until_at = now if until is None else _parse(until)
    if since is None:
        since_text = retained_from
        if retained_from is None:
            since_at = None
        else:
            since_at = _parse(retained_from)
    else:
        since_text = _iso(since_at)
    if retained_from is None:
        covered = False
    elif since is None:
        covered = True
    else:
        covered = _parse(retained_from) <= since_at
    if since_at is None:
        expected = 0
    else:
        expected = int((until_at - since_at).total_seconds() // interval)
    if cap and expected > MAX_SERIES_POINTS:
        raise WindowTooWide("The window has more than 300 points.")
    return {
        "retained_from": retained_from,
        "since": since_text,
        "until": _iso(until_at),
        "covered": covered,
        "expected": expected,
        "since_at": None if since_at is None else _iso(since_at),
        "until_at": _iso(until_at),
    }


def gauge_aggregate(points, expected):
    if not points:
        return {"count": 0, "expected": expected}
    minimum = min(value for _at, value in points)
    maximum = max(value for _at, value in points)
    total = 0
    for _at, value in points:
        total += value
    return {
        "mean": number(total / len(points)),
        "min": number(minimum),
        "min_at": next(at for at, value in points if value == minimum),
        "max": number(maximum),
        "max_at": next(at for at, value in points if value == maximum),
        "count": len(points),
        "expected": expected,
    }


def counter_aggregate(points, expected):
    if not points:
        return None
    maximum = max(value for _at, value in points)
    total = 0
    for _at, value in points:
        total += value
    return {
        "total": number(total),
        "max": number(maximum),
        "max_at": next(at for at, value in points if value == maximum),
        "count": len(points),
        "expected": expected,
    }


def number(value):
    if isinstance(value, bool) or isinstance(value, int):
        return value
    if value == int(value):
        return int(value)
    return value


def stamp(at):
    if isinstance(at, datetime):
        return _iso(at)
    return _iso(_parse(at))


# -----
# Internal
# -----


def _parse(value):
    if value is None:
        return None
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        raise NaiveTimestamp("Timestamp must include a timezone.")
    return parsed.astimezone(timezone.utc)


def _iso(value):
    text = value.astimezone(timezone.utc).replace(microsecond=0).isoformat()
    return text
