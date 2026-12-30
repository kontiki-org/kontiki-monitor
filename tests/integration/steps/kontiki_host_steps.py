import json
import os
import subprocess
import time
from datetime import datetime, timedelta

import yaml
from behave import given, then, when

from tests.integration.steps.steps import (
    _assert_payload_matches,
    _expand_current_dir,
    _payload_as_dict,
    _scenario_dir,
)
from tests.support.disk_fixture import start_kontiki_host_disk_container
from tests.support.fake_docker import FakeDocker
from tests.support.harness import start_kontiki_subprocess
from tests.support.host_fs_fixture import write_filesystem_tree
from tests.support.host_proc_fixture import write_host_processes
from tests.support.kontiki_host_runner import (
    control_call,
    start_kontiki_host_process,
    wait_until_ready,
    write_host_config,
)

_HOST_ENTRYPOINT = "kontiki_host.service.KontikiHostService"


def _load_config(context, text):
    return yaml.safe_load(_expand_current_dir(context, text.strip())) or {}


def _service_name(config):
    return (config.get("kontiki") or {}).get("service_name") or "kontiki-host"


def _socket_path(socket_url):
    if socket_url.startswith("unix://"):
        return socket_url[len("unix://") :]
    return socket_url


def _control(context, request):
    control_call(context.kontiki_host_control, request)


def _pull_docker(context, at=None):
    request = {"op": "sample_docker"}
    if at is not None:
        request["at"] = at
    _control(context, request)


@given("the kontiki-host is running with the following configuration")
def step_kontiki_host_running(context):
    config = _load_config(context, context.text)
    context.kontiki_host_name = _service_name(config)
    if "disk" in context.scenario.effective_tags:
        fixture = start_kontiki_host_disk_container(config)
        context.disk_fixture = fixture
        time.sleep(5)
        name = fixture["container_name"]
        running = subprocess.check_output(
            ["docker", "inspect", "-f", "{{.State.Running}}", name],
            text=True,
        ).strip()
        if running != "true":
            logs = subprocess.check_output(["docker", "logs", name], text=True)
            raise RuntimeError("kontiki-host container not running. logs:\n%s" % logs)
        return
    app = config.get("app") or {}
    host = app.get("host") or {}
    context.kontiki_host_proc_path = host.get("proc_path")
    docker = app.get("docker")
    directory = _scenario_dir(context)
    if docker:
        context.fake_docker = FakeDocker(_socket_path(docker["socket"]))
    path = write_host_config(directory, config)
    control_path = os.path.join(directory, "control.sock")
    proc = start_kontiki_host_process(path, control_path)
    context.kontiki_host_process = proc
    context.kontiki_host_control = control_path
    wait_until_ready(proc, control_path)


@when("I start the kontiki-host with the following configuration")
def step_start_kontiki_host(context):
    config = _load_config(context, context.text)
    proc, config_path = start_kontiki_subprocess(_HOST_ENTRYPOINT, config)
    context.kontiki_host_process = proc
    context.kontiki_host_config_path = config_path


@then("the kontiki-host fails to start")
def step_kontiki_host_fails_to_start(context):
    proc = context.kontiki_host_process
    assert proc is not None, "kontiki-host was not started"
    deadline = time.time() + 15
    while time.time() < deadline:
        if proc.poll() is not None:
            return
        time.sleep(0.25)
    stderr = ""
    if proc.stderr is not None:
        stderr = proc.stderr.read().decode(errors="replace")
    assert False, "kontiki-host is still running; expected startup failure\n%s" % stderr


@when("I call the RPC {method_name} on the kontiki-host with the following arguments")
def step_call_kontiki_host_rpc(context, method_name):
    raw = _expand_current_dir(context, context.text.strip()) if context.text else "{}"
    payload = json.loads(raw) if raw else {}
    context.last_rpc_error = None
    try:
        context.last_rpc_result = context.runner.call(
            context.kontiki_host_name, method_name, **payload
        )
    except Exception as exc:
        context.last_rpc_result = None
        context.last_rpc_error = exc


@then("the kontiki-host RPC call succeeds")
def step_kontiki_host_rpc_succeeds(context):
    if context.last_rpc_error is not None:
        raise AssertionError(
            "Expected RPC success, got error: %s" % context.last_rpc_error
        )


@then("the kontiki-host RPC response is")
def step_kontiki_host_rpc_response_is(context):
    raw = _expand_current_dir(context, context.text.strip()) if context.text else "{}"
    expected = json.loads(raw) if raw else {}
    actual = _payload_as_dict(context.last_rpc_result)
    _assert_payload_matches(expected, actual, context.placeholders)


@then("the kontiki-host RPC call fails with a {code}")
def step_kontiki_host_rpc_fails(context, code):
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


@given('the clock is "{moment}"')
def step_clock_is(context, moment):
    _control(context, {"op": "clock", "at": moment})


@when("the host takes a sample from the following reading")
def step_host_sample(context):
    raw = json.loads(context.text)
    _control(context, {"op": "record", "reading": raw})


@when("the following processes are present on the host")
def step_processes_present(context):
    write_host_processes(context.kontiki_host_proc_path, json.loads(context.text))


@when('the following filesystem tree exists under "{root}"')
def step_filesystem_tree_exists(context, root):
    path = _expand_current_dir(context, root)
    write_filesystem_tree(path, json.loads(context.text))


@when("the Docker daemon reports the following containers")
def step_docker_reports(context):
    context.fake_docker.set_containers(json.loads(context.text))


@when("the host takes a Docker sample from the following reading")
def step_docker_sample(context):
    reading = json.loads(context.text)
    for item in reading["containers"]:
        context.fake_docker.set_stats(
            item["id"], item["cpu_percent"], item["memory_bytes"]
        )
    _pull_docker(context, reading["at"])


@when("the Docker daemon emits the following events")
def step_docker_emits(context):
    context.fake_docker.set_events(json.loads(context.text))
    _pull_docker(context)


@when("the Docker event stream disconnects")
def step_docker_stream_disconnects(context):
    # The client opens a fresh GET on the next pull; nothing stays connected.
    _ = context


@when("the Docker daemon replays the following events")
def step_docker_replays(context):
    context.fake_docker.set_events(json.loads(context.text))
    _pull_docker(context)


@when("the Docker daemon is unreachable")
def step_docker_unreachable(context):
    context.fake_docker.stop()
    context.fake_docker = None


@when(
    'the Docker daemon emits 301 die events for "{container_id}" '
    'one second apart from "{origin}"'
)
def step_docker_emits_301(context, container_id, origin):
    start = datetime.fromisoformat(origin)
    events = []
    for index in range(301):
        moment = start + timedelta(seconds=index)
        events.append(
            {
                "at": moment.isoformat(),
                "type": "die",
                "id": container_id,
                "name": "worker",
                "image": "registry.example/worker:2",
                "image_id": "sha256:bbb",
                "exit_code": 1,
            }
        )
    context.fake_docker.set_events(events)
    _pull_docker(context)


@then("the response lists 300 container events")
def step_response_lists_300(context):
    events = context.last_rpc_result["events"]
    assert len(events) == 300, "Expected 300 events, got %s" % len(events)


@then('the oldest container event is at "{moment}"')
def step_oldest_event(context, moment):
    events = context.last_rpc_result["events"]
    assert events[0]["at"] == moment, "Oldest event is %s" % events[0]["at"]


@then('the newest container event is at "{moment}"')
def step_newest_event(context, moment):
    events = context.last_rpc_result["events"]
    assert events[-1]["at"] == moment, "Newest event is %s" % events[-1]["at"]
