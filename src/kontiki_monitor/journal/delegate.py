import logging
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

from kontiki.delegate import ServiceDelegate

from kontiki_monitor.journal.store import Store
from kontiki_monitor.models import Scope, scope_payload

WINDOWS = {"1h": 3600, "6h": 6 * 3600, "24h": 86400, "7d": 7 * 86400}


class ReportNotFound(Exception):
    code = "REPORT_NOT_FOUND"


class ReportNotReady(Exception):
    code = "REPORT_NOT_READY"


class EmptyInstructions(Exception):
    code = "EMPTY_INSTRUCTIONS"


class AnalysisDisabled(Exception):
    code = "ANALYSIS_DISABLED"


PREAMBLE = (
    "The synthesis is Markdown.\n"
    "It answers the mission.\n"
    "It is written in the language of the mission.\n"
    "It relies on the tools and the input."
)

REFINE = (
    "Earlier analysis from a previous run. It may be wrong. "
    "It is not a source of facts.\n"
    "Mission: {{prompt}}\n"
    "Synthesis: {{synthesis}}\n"
    "\n"
    "{{mission}}\n"
    "\n"
    "Answer this mission, in its language. Its wording decides the synthesis. "
    "A claim from the earlier analysis counts only when this run's tools show it. "
    "When the period is no longer covered, keep what is inherited separate "
    "from what this run verified."
)

RESPONSE_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["synthesis"],
    "properties": {
        "synthesis": {"type": "string", "minLength": 1},
    },
}


class JournalDelegate(ServiceDelegate):
    def __init__(self, messenger, registry):
        super().__init__()
        self._messenger = messenger
        self._registry = registry

    async def setup(self):
        self._store = None
        self._analysis = self.container.settings.app.observer.analysis
        if self._analysis is None:
            logging.info("journal off")
            return
        self._store = Store(self._analysis.sqlite_path)
        logging.info("journal ready path=%s", self._analysis.sqlite_path)

    async def stop(self):
        if self._store is None:
            return
        self._store.close()

    async def open_run(self, origin, scope=None, window=None, instructions=None):
        self._require_analysis()
        if origin == "auto":
            if self._store.auto_pending():
                logging.warning("auto run already pending")
                return
            scope = Scope(kind="system")
            window = None
            since = self._store.latest_auto_until()
            if since is None:
                since = await self._registry.retained_from()
                logging.info("auto since from retained_from since=%s", since)
            until = _now()
        else:
            until_at = datetime.now(timezone.utc)
            since_at = until_at - timedelta(seconds=WINDOWS[window])
            since = since_at.isoformat()
            until = until_at.isoformat()
        if origin == "manual":
            mission = instructions
        else:
            mission = _text(self._analysis.auto.prompt)
        sent = _join(PREAMBLE, mission)
        return await self._start(
            origin, scope, window, since, until, mission, sent, None
        )

    async def refine(self, run_id, instructions):
        self._require_analysis()
        mission = instructions.strip()
        if mission == "":
            raise EmptyInstructions("Instructions are empty.")
        parent = self._store.get(run_id)
        if parent is None:
            raise ReportNotFound("Report not found.")
        if parent["status"] != "ready":
            raise ReportNotReady("Report is not ready.")
        scope = Scope(kind=parent["scope_kind"], name=parent["scope_name"])
        sent = _join(
            PREAMBLE,
            _fill(REFINE, parent["prompt"], parent["synthesis"], mission),
        )
        return await self._start(
            "refine",
            scope,
            parent["window"],
            parent["since_at"],
            parent["until_at"],
            mission,
            sent,
            run_id,
        )

    async def complete(self, payload):
        ref = payload["ref"]
        run = self._store.pending(ref)
        if run is None:
            logging.warning("run terminal ignored ref=%s", ref)
            return
        tokens = _token_total(payload)
        result = payload["result"]
        if not isinstance(result, dict) or "synthesis" not in result:
            self._store.fail(ref, "UNUSABLE_RESULT", "Synthesis is empty.", tokens)
            logging.warning("run unusable id=%s", ref)
            return
        synthesis = result["synthesis"]
        if not isinstance(synthesis, str) or synthesis == "":
            self._store.fail(ref, "UNUSABLE_RESULT", "Synthesis is empty.", tokens)
            logging.warning("run unusable id=%s", ref)
            return
        if not self._store.ready(ref, synthesis, tokens):
            return
        logging.info("run ready id=%s origin=%s tokens=%s", ref, run["origin"], tokens)

    async def fail(self, payload):
        ref = payload["ref"]
        tokens = _token_total(payload)
        if not self._store.fail(ref, payload["code"], payload["message"], tokens):
            logging.warning("run terminal ignored ref=%s", ref)
            return
        logging.info("run failed id=%s code=%s tokens=%s", ref, payload["code"], tokens)

    async def expire(self):
        count = self._store.expire(self._analysis.run_timeout_seconds)
        if count:
            logging.info("expired runs count=%s", count)

    def list_reports(self):
        self._require_analysis()
        return self._store.list_reports()

    def get_report(self, run_id):
        self._require_analysis()
        return self._store.get_report(run_id)

    def delete_report(self, run_id):
        self._require_analysis()
        row = self._store.get(run_id)
        if row is None:
            raise ReportNotFound("Report not found.")
        if row["status"] == "pending":
            raise ReportNotReady("Report is not ready.")
        self._store.delete(run_id)
        logging.info("report deleted id=%s", run_id)
        return {}

    async def _start(
        self, origin, scope, window, since, until, mission, sent, parent_id
    ):
        payload = _input(origin, scope, window, since, until)
        session = await self._messenger.open_session(peer="ai")
        run_id = str(uuid.uuid4())
        created_at = _now()
        self._store.create(
            run_id,
            origin,
            scope,
            window,
            since,
            until,
            mission,
            created_at,
            parent_id,
        )
        await self.add_context({"instructions": sent, "input": payload})
        await session.publish(
            "ai.run.requested",
            {
                "ref": run_id,
                "profile": self._analysis.ai_profile,
                "instructions": sent,
                "input": payload,
                "response_schema": RESPONSE_SCHEMA,
            },
        )
        logging.info("run started id=%s origin=%s", run_id, origin)
        return {"id": run_id}

    def _require_analysis(self):
        if self._analysis is None:
            raise AnalysisDisabled("Analysis is disabled.")


# -----
# Internal
# -----


def _now():
    return datetime.now(timezone.utc).isoformat()


def _token_total(payload):
    usage = payload.get("usage")
    if usage is None:
        return None
    total = usage["tokens"]["total"]
    if total is None:
        return None
    return total


def _join(preamble, mission):
    return preamble + "\n\n" + mission


def _fill(template, prompt, synthesis, mission):
    return (
        template.replace("{{prompt}}", prompt)
        .replace("{{synthesis}}", synthesis)
        .replace("{{mission}}", mission)
    )


def _text(path):
    text = Path(path).read_text()
    if text.endswith("\n"):
        text = text[:-1]
    return text


def _input(origin, scope, window, since, until):
    payload = {
        "origin": origin,
        "scope": scope_payload(scope.kind, scope.name),
        "since": since,
        "until": until,
    }
    if window is not None:
        payload["window"] = window
    return payload
