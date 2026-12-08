import json
import os
import sqlite3
import subprocess
import tempfile
import time
from datetime import datetime, timedelta, timezone

import yaml
from behave import given, then, when
from pydantic import BaseModel

# Must match poll_interval_seconds in @fleet_state / @alert_silences / @disk configs.
FLEET_TEST_POLL_INTERVAL_SECONDS = 8
DISK_TEST_POLL_INTERVAL_SECONDS = 8
# Must match exception-fingerprint-normalized-alerts.feature Background.
EXCEPTION_FINGERPRINT_POLL_INTERVAL_SECONDS = 2
EXCEPTION_RECOVER_AFTER_SECONDS = 3

from tests.integration.utils import (
    start_host_check_for_scenario,
    start_kontiki_monitor_subprocess,
)
from tests.support.disk_fixture import fill_mount, make_path_unavailable
from tests.support.harness import safe_unlink
from tests.support.mocks import SENTINEL_MOCK, ServiceRegistryMock

CATCHER = "alert-normalized-event-catcher"
SUT_NAME = "kontiki-monitor"
HOST_CHECK_NAME = "host-check-service"
PUBLISHER_NAME = "notification-publisher"
REGISTRY_MOCK = "ServiceRegistry"
SILENCE_RPC_METHODS = ("add_silence", "clear_silence")
CURRENT_DIR_TOKEN = "[CURRENT_DIR]"


def _scenario_dir(context):
    if not context.scenario_dir:
        context.scenario_dir = tempfile.mkdtemp(prefix="km-scenario-")
    return context.scenario_dir


def _expand_current_dir(context, text):
    return text.replace(CURRENT_DIR_TOKEN, _scenario_dir(context))


def _resolve_path(context, path):
    return _expand_current_dir(context, path)


def _load_kontiki_monitor_config(context, text):
    return yaml.safe_load(_expand_current_dir(context, text.strip())) or {}


def _start_kontiki_monitor(context, config, require_ready=True):
    safe_unlink(context.kontiki_monitor_config_path)
    proc, config_path = start_kontiki_monitor_subprocess(
        config, amqp_disconnected=bool(getattr(context, "amqp_disconnected", False))
    )
    context.kontiki_monitor_process = proc
    context.kontiki_monitor_config_path = config_path
    context.kontiki_monitor_config = config
    if not require_ready:
        return
    time.sleep(5)
    if proc.poll() is not None:
        stderr = (
            proc.stderr.read().decode(errors="replace") if proc.stderr else ""
        ) or "(empty)"
        raise RuntimeError(
            "kontiki-monitor subprocess exited before step. stderr:\n%s" % stderr
        )


def _stop_kontiki_monitor(context):
    proc = context.kontiki_monitor_process
    if proc is None:
        return
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=5)
    context.kontiki_monitor_process = None


def _present_instant(value):
    if not isinstance(value, str) or value == "":
        return False
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return abs(datetime.now(timezone.utc) - parsed) <= timedelta(minutes=5)


def _since_24h(actual, parent):
    if not isinstance(parent, dict):
        return False
    until = parent.get("until")
    if until is None:
        until = parent.get("until_at")
    if not isinstance(until, str) or not isinstance(actual, str):
        return False
    return datetime.fromisoformat(actual) == datetime.fromisoformat(until) - timedelta(
        hours=24
    )


def _normalize_actual_for_placeholders(expected, actual, binds=None, parent=None):
    if binds is None:
        binds = {}
    if expected == "*":
        return "*"
    if expected == "[RUN_ID]":
        if "run_id" not in binds:
            binds["run_id"] = actual
        if actual == binds["run_id"]:
            return expected
        return actual
    if expected == "[TIMESTAMP]" and _present_instant(actual):
        return expected
    if expected == "[SINCE:24h]" and _since_24h(actual, parent):
        return expected
    if isinstance(expected, dict) and isinstance(actual, dict):
        normalized = {}
        for key, expected_value in expected.items():
            if key not in actual:
                continue
            if (
                key == "used_percent"
                and isinstance(expected_value, int)
                and isinstance(actual[key], int)
                and actual[key] >= expected_value
            ):
                # Container fill may land slightly above the requested percent.
                normalized[key] = expected_value
                continue
            normalized[key] = _normalize_actual_for_placeholders(
                expected_value, actual[key], binds, actual
            )
        return normalized

    if isinstance(expected, list) and isinstance(actual, list):
        normalized = []
        for idx, expected_item in enumerate(expected):
            if idx < len(actual):
                normalized.append(
                    _normalize_actual_for_placeholders(
                        expected_item, actual[idx], binds, actual[idx]
                    )
                )
        return normalized

    return actual


def _payload_as_dict(payload):
    if isinstance(payload, dict):
        return payload
    if isinstance(payload, BaseModel):
        return payload.model_dump(mode="json")
    if isinstance(payload, list):
        return [_payload_as_dict(item) for item in payload]
    return payload


def _assert_payload_matches(expected, actual, binds=None):
    if isinstance(expected, list) and isinstance(actual, list):
        assert len(actual) == len(expected), "Expected %s items, got %s: %s" % (
            len(expected),
            len(actual),
            actual,
        )
    normalized = _normalize_actual_for_placeholders(expected, actual, binds)
    assert normalized == expected, "Expected %s, got %s" % (expected, actual)


def _call_sut_rpc(context, method_name, payload):
    if method_name in SILENCE_RPC_METHODS and "service_name" in payload:
        name = payload["service_name"]
        rest = {key: value for key, value in payload.items() if key != "service_name"}
        return context.runner.call(SUT_NAME, method_name, name, **rest)
    return context.runner.call(SUT_NAME, method_name, **payload)


@given("the kontiki-monitor is running with the following configuration")
def step_service_running_with_configuration(context):
    config = _load_kontiki_monitor_config(context, context.text)
    if _scenario_waits(context, 70):
        # Auto reads retained_from from the registry. The feature leaves that
        # instant as [TIMESTAMP], so the mock answers with the current time.
        context.manager.add_remote_return_value(
            REGISTRY_MOCK,
            [{"timestamp": datetime.now(timezone.utc).isoformat()}],
        )
    _start_kontiki_monitor(context, config, require_ready=True)


@when("I start the kontiki-monitor with the following configuration")
def step_start_kontiki_monitor(context):
    config = _load_kontiki_monitor_config(context, context.text)
    _start_kontiki_monitor(context, config, require_ready=False)


@when("the kontiki-monitor process restarts")
def step_kontiki_monitor_restarts(context):
    config = context.kontiki_monitor_config
    assert config is not None, "kontiki-monitor was not started in this scenario"
    _stop_kontiki_monitor(context)
    _start_kontiki_monitor(context, config, require_ready=True)


@then("the kontiki-monitor fails to start")
def step_kontiki_monitor_fails_to_start(context):
    proc = context.kontiki_monitor_process
    assert proc is not None, "kontiki-monitor was not started"
    deadline = time.time() + 15
    while time.time() < deadline:
        if proc.poll() is not None:
            return
        time.sleep(0.25)
    assert False, "kontiki-monitor is still running; expected startup failure"


@given('the silences file at "{path}" does not exist')
def step_silences_file_does_not_exist(context, path):
    resolved = _resolve_path(context, path)
    parent = os.path.dirname(resolved)
    if parent:
        os.makedirs(parent, exist_ok=True)
    if os.path.isfile(resolved):
        os.unlink(resolved)


@given('the silences file at "{path}" contains')
def step_silences_file_contains_given(context, path):
    resolved = _resolve_path(context, path)
    parent = os.path.dirname(resolved)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(resolved, "w", encoding="utf-8") as handle:
        handle.write(context.text.strip())
        handle.write("\n")


@then('the silences file at "{path}" contains')
def step_silences_file_contains_then(context, path):
    resolved = _resolve_path(context, path)
    expected = json.loads(context.text.strip()) if context.text else None
    with open(resolved, encoding="utf-8") as handle:
        actual = json.load(handle)
    assert actual == expected, "Expected silences file %s, got %s" % (expected, actual)


@given("the host-check-service is running with the following configuration")
def step_host_check_running_with_configuration(context):
    config = yaml.safe_load(context.text.strip()) or {}
    start_host_check_for_scenario(context, config)
    time.sleep(5)
    proc = context.host_check_process
    if proc is not None and proc.poll() is not None:
        stderr = (
            proc.stderr.read().decode(errors="replace") if proc.stderr else ""
        ) or "(empty)"
        raise RuntimeError(
            "host-check-service subprocess exited before step. stderr:\n%s" % stderr
        )
    fixture = context.host_check_disk_fixture
    if fixture is not None:
        name = fixture["container_name"]
        running = subprocess.check_output(
            ["docker", "inspect", "-f", "{{.State.Running}}", name],
            text=True,
        ).strip()
        if running != "true":
            logs = subprocess.check_output(["docker", "logs", name], text=True)
            raise RuntimeError(
                "host-check-service container not running. logs:\n%s" % logs
            )


@when("a disk usage poll observes the mounts filled as follows")
def step_disk_poll_observes_mounts_filled(context):
    fixture = context.host_check_disk_fixture
    assert fixture, "host-check disk fixture container is not running"
    for row in context.table:
        container_path = row["path"]
        percent = row["percent"]
        actual = fill_mount(fixture, container_path, percent)
        assert actual >= int(percent), "Mount %s filled to %s%%, expected >= %s%%" % (
            container_path,
            actual,
            percent,
        )
    context.manager.clean_events(CATCHER)
    time.sleep(DISK_TEST_POLL_INTERVAL_SECONDS + 5)


@when('a disk usage poll observes path "{path}" as unavailable with error')
def step_disk_poll_observes_path_unavailable(context, path):
    _ = context.text
    fixture = context.host_check_disk_fixture
    assert fixture, "host-check disk fixture container is not running"
    make_path_unavailable(fixture, path)
    # Keep prior events (e.g. disk_space_high open) for transition Then steps.
    time.sleep(DISK_TEST_POLL_INTERVAL_SECONDS + 5)


@when("the Messenger is disconnected")
def step_messenger_is_disconnected(context):
    # Tag @amqp_disconnected already patched Messenger.publish in the SUT process.
    assert getattr(context, "amqp_disconnected", False), (
        "Scenario must be tagged @amqp_disconnected so the harness disconnects "
        "Messenger.publish"
    )


@when('a "{event_type}" event is published with payload')
def step_publish_registry_event_with_payload(context, event_type):
    payload = json.loads(context.text.strip()) if context.text else {}
    context.manager.clean_events(CATCHER)
    context.runner.call(
        PUBLISHER_NAME,
        "publish_event",
        event_type=event_type,
        payload=payload,
    )
    time.sleep(1)


@when("a fleet poll observes the Service Registry returning the following services")
def step_fleet_poll_observes_registry_services(context):
    services = json.loads(context.text.strip()) if context.text else {}
    context.manager.add_remote_return_value(REGISTRY_MOCK, services)
    context.manager.clean_events(CATCHER)
    time.sleep(FLEET_TEST_POLL_INTERVAL_SECONDS + 5)


@when("an exception fingerprint poll runs after the recover window")
def step_exception_fingerprint_poll_after_recover_window(context):
    context.manager.clean_events(CATCHER)
    time.sleep(
        EXCEPTION_RECOVER_AFTER_SECONDS
        + EXCEPTION_FINGERPRINT_POLL_INTERVAL_SECONDS
        + 5
    )


@then('an "{event_type}" event is published with payload')
def step_assert_event_with_payload(context, event_type):
    expected_payload = json.loads(context.text.strip()) if context.text else {}
    deadline = time.time() + 15
    last_events = []
    while time.time() < deadline:
        last_events = (
            context.manager.get_events(CATCHER, wait_for_events=1, timeout=2) or []
        )
        for event in last_events:
            if event.get("event_type") != event_type:
                continue
            actual_payload = _payload_as_dict(event.get("payload", {}))
            normalized = _normalize_actual_for_placeholders(
                expected_payload, actual_payload
            )
            if normalized == expected_payload:
                return
        time.sleep(0.25)

    assert False, "No matching %s event.\nExpected: %s\nRecent events: %s" % (
        event_type,
        expected_payload,
        last_events,
    )


@then('no "{event_type}" event is published')
def step_no_event_published(context, event_type):
    time.sleep(1)
    events = context.manager.get_events(CATCHER, wait_for_events=1, timeout=1) or []
    matching = [event for event in events if event.get("event_type") == event_type]
    assert not matching, "Unexpected %s events: %s" % (event_type, matching)


@then('no "{event_type}" event is published with event_type "{inner_event_type}"')
def step_no_alert_with_inner_event_type(context, event_type, inner_event_type):
    time.sleep(0.5)
    events = context.manager.get_events(CATCHER, wait_for_events=1, timeout=1) or []
    for event in events:
        if event.get("event_type") != event_type:
            continue
        payload = _payload_as_dict(event.get("payload", {}))
        if payload.get("event_type") == inner_event_type:
            assert False, "Unexpected alert with event_type=%s: %s" % (
                inner_event_type,
                payload,
            )


@then('no "{event_type}" event is published for service_name "{service_name}"')
def step_no_alert_for_service_name(context, event_type, service_name):
    time.sleep(0.5)
    events = context.manager.get_events(CATCHER, wait_for_events=1, timeout=1) or []
    for event in events:
        if event.get("event_type") != event_type:
            continue
        payload = _payload_as_dict(event.get("payload", {}))
        attributes = payload.get("attributes") or {}
        if attributes.get("service_name") == service_name:
            assert False, "Unexpected alert for service_name=%s: %s" % (
                service_name,
                payload,
            )


@when(
    "I call the RPC {method_name} on the kontiki-monitor with the following arguments"
)
def step_call_rpc(context, method_name):
    payload = json.loads(context.text.strip()) if context.text else {}
    _queue_registry_returns(context)
    if method_name in SILENCE_RPC_METHODS:
        context.manager.clean_events(CATCHER)
    context.last_rpc_error = None
    try:
        context.last_rpc_result = _call_sut_rpc(context, method_name, payload)
    except Exception as exc:
        context.last_rpc_result = None
        context.last_rpc_error = exc


@when(
    "I call the RPC {method_name} on the host-check-service with the following arguments"
)
def step_call_host_check_rpc(context, method_name):
    payload = json.loads(context.text.strip()) if context.text else {}
    context.last_rpc_error = None
    try:
        context.last_rpc_result = context.runner.call(
            HOST_CHECK_NAME, method_name, **payload
        )
    except Exception as exc:
        context.last_rpc_result = None
        context.last_rpc_error = exc


@then("the kontiki-monitor RPC call succeeds")
def step_rpc_succeeds(context):
    if context.last_rpc_error is not None:
        raise AssertionError(
            "Expected RPC success, got error: %s" % context.last_rpc_error
        )


@then("the host-check-service RPC call succeeds")
def step_host_check_rpc_succeeds(context):
    if context.last_rpc_error is not None:
        raise AssertionError(
            "Expected RPC success, got error: %s" % context.last_rpc_error
        )


@then("the kontiki-monitor RPC response is")
def step_rpc_response_is(context):
    expected = json.loads(context.text.strip()) if context.text else {}
    actual = _payload_as_dict(context.last_rpc_result)
    _assert_payload_matches(expected, actual, context.placeholders)


@then("the host-check-service RPC response is")
def step_host_check_rpc_response_is(context):
    expected = json.loads(context.text.strip()) if context.text else {}
    actual = _payload_as_dict(context.last_rpc_result)
    _assert_payload_matches(expected, actual)


@then("the kontiki-monitor RPC response includes the event types")
def step_rpc_response_includes_event_types(context):
    expected_event_types = json.loads(context.text.strip()) if context.text else []
    actual = _payload_as_dict(context.last_rpc_result)
    categories = actual.get("categories") or []
    found = []
    for category in categories:
        found.extend(category.get("event_types") or [])
    by_type = {item.get("event_type"): item for item in found}
    for expected in expected_event_types:
        event_type = expected.get("event_type")
        assert event_type in by_type, "Missing event_type %s in %s" % (
            event_type,
            list(by_type),
        )
        assert (
            by_type[event_type] == expected
        ), "Event type mismatch for %s: %s vs %s" % (
            event_type,
            by_type[event_type],
            expected,
        )


_SCRIPT_STEP_TIMEOUT_SECONDS = 20


def _wait_until(predicate, message):
    deadline = time.time() + _SCRIPT_STEP_TIMEOUT_SECONDS
    while time.time() < deadline:
        if predicate():
            return
        time.sleep(0.05)
    raise AssertionError(message)


def _header_map(headers):
    return {str(key).lower(): value for key, value in headers.items()}


@when("a sentinel heartbeat cycle runs")
def step_sentinel_heartbeat_cycle_runs(context):
    context.manager.clean_events(CATCHER)


@then(
    "the monitor calls the RPC get_services on the Service Registry "
    "with the following arguments"
)
def step_monitor_calls_get_services(context):
    expected = json.loads(context.text.strip()) if context.text else {}
    index = context.sentinel_rpc_index

    def ready():
        calls = context.manager.get_remote_calls(REGISTRY_MOCK) or []
        return len(calls) > index

    _wait_until(ready, "monitor did not call ServiceRegistry.get_services")
    args, kwargs = context.manager.get_remote_calls(REGISTRY_MOCK)[index]
    assert args == (), "Expected no positional arguments, got %s" % (args,)
    assert kwargs == expected, "Expected arguments %s, got %s" % (expected, kwargs)
    context.sentinel_rpc_index = index + 1


@when("the Service Registry RPC response is")
def step_registry_rpc_response_is(context):
    _ = context


@when("the Service Registry RPC call fails")
def step_registry_rpc_call_fails(context):
    _ = context


@then('the monitor sends a POST request to "{url}" with the following request')
def step_monitor_sends_post(context, url):
    expected = json.loads(context.text.strip()) if context.text else {}
    index = context.sentinel_http_index

    def ready():
        requests = context.manager.get_http_requests(SENTINEL_MOCK) or []
        return len(requests) > index

    _wait_until(ready, "monitor did not POST %s" % url)
    request = context.manager.get_http_requests(SENTINEL_MOCK)[index]
    assert request["url"] == url, "Expected POST %s, got %s" % (url, request)
    assert request["body"] == expected.get("body", ""), "Expected body %r, got %r" % (
        expected.get("body", ""),
        request["body"],
    )
    actual_headers = _header_map(request["headers"])
    for key, value in (expected.get("headers") or {}).items():
        actual = actual_headers.get(str(key).lower())
        assert actual == value, "Expected header %s=%r, got %r in %s" % (
            key,
            value,
            actual,
            request["headers"],
        )
    context.sentinel_http_index = index + 1


@when("the sentinel returns status {status:d} for that POST")
def step_sentinel_returns_status(context, status):
    _ = context, status


@when("the sentinel is unreachable for that POST")
def step_sentinel_is_unreachable(context):
    _ = context


def _assert_no_new_sentinel_post(context, url):
    requests = context.manager.get_http_requests(SENTINEL_MOCK) or []
    new_requests = requests[context.sentinel_http_index :]
    if url is None:
        assert not new_requests, "Unexpected sentinel POST: %s" % (new_requests,)
        return
    matching = [item for item in new_requests if item.get("url") == url]
    assert not matching, "Unexpected POST to %s: %s" % (url, matching)


@then('the monitor sends no POST request to "{url}"')
def step_monitor_sends_no_post(context, url):
    time.sleep(1)
    _assert_no_new_sentinel_post(context, url)


@then("the monitor sends no sentinel heartbeat POST")
def step_monitor_sends_no_sentinel_post(context):
    time.sleep(2)
    _assert_no_new_sentinel_post(context, None)


JOURNAL_COLUMNS = (
    "id",
    "origin",
    "scope_kind",
    "scope_name",
    "window",
    "since_at",
    "until_at",
    "status",
    "prompt",
    "synthesis",
    "code",
    "message",
    "tokens",
    "parent_id",
    "created_at",
)


def _queue_registry_returns(context):
    """Queue the registry bodies written after this call, before the RPC blocks."""
    groups = []
    current = None
    for step in context.scenario.steps:
        if step.step_type == "when" and step.name.startswith("I call the RPC "):
            current = []
            groups.append(current)
            continue
        if current is not None and step.name.startswith(
            "the Service Registry RPC response for "
        ):
            current.append(json.loads(step.text))
    index = context.rpc_queue_index
    context.rpc_queue_index = index + 1
    if index >= len(groups):
        return
    for value in groups[index]:
        context.manager.add_remote_return_value(REGISTRY_MOCK, value)


def _fill_placeholders(value, binds):
    if value == "[RUN_ID]":
        return binds["run_id"]
    if isinstance(value, dict):
        return {key: _fill_placeholders(item, binds) for key, item in value.items()}
    if isinstance(value, list):
        return [_fill_placeholders(item, binds) for item in value]
    return value


def _journal_path(context):
    return context.kontiki_monitor_config["app"]["observer"]["analysis"]["sqlite_path"]


def _journal_table(table):
    rows = []
    for row in table:
        item = {}
        for heading in table.headings:
            cell = row[heading].strip()
            if cell == "":
                item[heading] = None
            elif heading == "tokens":
                item[heading] = int(cell)
            else:
                item[heading] = cell
        rows.append(item)
    return rows


def _write_journal(context):
    rows = _journal_table(context.table)
    connection = sqlite3.connect(_journal_path(context))
    connection.execute("DELETE FROM runs")
    for item in rows:
        connection.execute(
            """
            INSERT INTO runs (
                id, origin, scope_kind, scope_name, window, since_at, until_at,
                status, prompt, synthesis, code, message, tokens, parent_id, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            tuple(item[column] for column in JOURNAL_COLUMNS),
        )
    connection.commit()
    connection.close()


def _read_journal(context):
    connection = sqlite3.connect(_journal_path(context))
    connection.row_factory = sqlite3.Row
    fetched = connection.execute(
        "SELECT * FROM runs ORDER BY created_at ASC, rowid ASC"
    ).fetchall()
    connection.close()
    rows = []
    for item in fetched:
        rows.append({column: item[column] for column in JOURNAL_COLUMNS})
    return rows


def _journal_matches(context):
    expected = _journal_table(context.table)
    actual = _read_journal(context)
    if len(actual) != len(expected):
        return False
    normalized = _normalize_actual_for_placeholders(
        expected, actual, context.placeholders
    )
    return normalized == expected


@given('the file "{path}" contains')
def step_file_contains(context, path):
    resolved = _resolve_path(context, path)
    parent = os.path.dirname(resolved)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(resolved, "w", encoding="utf-8") as handle:
        handle.write(context.text)


@given("the journal contains")
def step_journal_contains_given(context):
    _write_journal(context)


@then("the journal contains")
def step_journal_contains_then(context):
    deadline = time.time() + 5
    while time.time() < deadline:
        if _journal_matches(context):
            return
        time.sleep(0.25)
    expected = _journal_table(context.table)
    actual = _read_journal(context)
    _assert_payload_matches(expected, actual, context.placeholders)


@then(
    "the kontiki-monitor calls the RPC {method_name} on the Service Registry "
    "with the following arguments"
)
def step_monitor_calls_registry(context, method_name):
    expected = json.loads(context.text.strip()) if context.text else {}
    index = context.registry_call_index

    def ready():
        calls = context.manager.get_remote_calls(REGISTRY_MOCK) or []
        return len(calls) > index

    _wait_until(ready, "kontiki-monitor did not call ServiceRegistry.%s" % method_name)
    args, kwargs = context.manager.get_remote_calls(REGISTRY_MOCK)[index]
    method = ServiceRegistryMock.methods[index]
    assert method == method_name, "Expected %s, got %s" % (method_name, method)
    assert args == (), "Expected no positional arguments, got %s" % (args,)
    assert kwargs == expected, "Expected arguments %s, got %s" % (expected, kwargs)
    context.registry_call_index = index + 1


@when("the Service Registry RPC response for {method_name} is")
def step_registry_response_for_method(context, method_name):
    _ = context, method_name


@then(
    "the kontiki-monitor publishes the ai.run.requested event "
    "with the following payload"
)
def step_publishes_ai_run_requested(context):
    expected = json.loads(context.text.strip()) if context.text else {}
    deadline = time.time() + 15
    last_events = []
    while time.time() < deadline:
        last_events = context.manager.get_events("kontiki-ai") or []
        for event in last_events:
            if event.get("event_type") != "ai.run.requested":
                continue
            actual = _payload_as_dict(event.get("payload", {}))
            normalized = _normalize_actual_for_placeholders(
                expected, actual, context.placeholders
            )
            if normalized == expected:
                return
        time.sleep(0.25)
    assert False, "No matching ai.run.requested event.\nExpected: %s\nRecent: %s" % (
        expected,
        last_events,
    )


@then("the kontiki-monitor does not publish an ai.run.requested event")
def step_does_not_publish_ai_run_requested(context):
    time.sleep(0.5)
    events = context.manager.get_events("kontiki-ai") or []
    matching = [
        event for event in events if event.get("event_type") == "ai.run.requested"
    ]
    assert not matching, "Unexpected ai.run.requested events: %s" % (matching,)


@when(
    "kontiki-ai returns the {event_type} event on the session "
    "with the following payload"
)
def step_ai_returns_on_session(context, event_type):
    payload = json.loads(context.text.strip()) if context.text else {}
    payload = _fill_placeholders(payload, context.placeholders)
    context.runner.call(
        "kontiki-ai",
        "return_on_session",
        event_type=event_type,
        payload=payload,
    )


@then("the kontiki-monitor RPC call fails with a {code}")
def step_rpc_call_fails_with_code(context, code):
    expected = json.loads(context.text.strip()) if context.text else {}
    error = context.last_rpc_error
    assert error is not None, "Expected RPC error %s, the call succeeded" % code
    assert error.code == expected["code"], "Expected code %s, got %s (%s)" % (
        expected["code"],
        error.code,
        error,
    )
    assert error.message == expected["message"], "Expected message %s, got %s" % (
        expected["message"],
        error.message,
    )


def _scenario_waits(context, seconds):
    name = "%s seconds have passed" % seconds
    return any(step.name == name for step in context.scenario.steps)


@when("{seconds:d} seconds have passed")
def step_seconds_have_passed(context, seconds):
    time.sleep(seconds)
