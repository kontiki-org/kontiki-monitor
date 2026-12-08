@observer
Feature: Refine revises one ready report
  In order to investigate further without starting another period
  As an operator
  I want a new run that keeps the parent's scope and period

  The journal table lists runs from oldest to newest. An empty cell is null.
  [RUN_ID] is the id of the refine run just published.
  [TIMESTAMP] is a present instant.
  The new mission is the text sent to refine. The preamble is not stored.
  The published instructions quote the parent mission and its synthesis.
  A refused refine leaves the journal as it was. Nothing is published.

  Background:
    Given the kontiki-monitor is running with the following configuration
      """
      kontiki:
        amqp:
          url: amqp://guest:guest@localhost/
        registration:
          disable: true
        peers:
          ai: kontiki-ai
      logging:
        version: 1
        disable_existing_loggers: false
        formatters:
          default:
            format: "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
            datefmt: "%Y-%m-%d %H:%M:%S"
        handlers:
          file:
            class: logging.FileHandler
            formatter: default
            filename: "[CURRENT_DIR]/observer-refine.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        monitor:
          poll_interval_seconds: 3600
        observer:
          analysis:
            sqlite_path: "[CURRENT_DIR]/observer.sqlite"
            ai_profile: ops
            run_timeout_seconds: 900
            recover_interval_seconds: 3600
      """

  Scenario: A ready report is revised on the same period
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt       | synthesis          | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh. | Nothing to report.   |      |         |        |           | 2026-12-04T15:00:00+00:00 |
    When I call the RPC refine on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1",
        "instructions": "Check the gap on catalog."
      }
      """
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nEarlier analysis from a previous run. It may be wrong. It is not a source of facts.\nMission: Read the mesh.\nSynthesis: Nothing to report.\n\nCheck the gap on catalog.\n\nAnswer this mission, in its language. Its wording decides the synthesis. A claim from the earlier analysis counts only when this run's tools show it. When the period is no longer covered, keep what is inherited separate from what this run verified.",
        "input": {
          "origin": "refine",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "2026-12-03T15:00:00+00:00",
          "until": "2026-12-04T15:00:00+00:00"
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1}
          }
        }
      }
      """
    Then the kontiki-monitor RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "The catalog gap is a publishing delay."
        }
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt                        | synthesis                                    | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh.                  | Nothing to report.                             |      |         |        |           | 2026-12-04T15:00:00+00:00 |
      | [RUN_ID] | refine | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Check the gap on catalog. | The catalog gap is a publishing delay. |      |         |        | parent-1  | [TIMESTAMP]               |

  Scenario: An unknown report is refused
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When I call the RPC refine on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "missing",
        "instructions": "Check the gap on catalog."
      }
      """
    Then the kontiki-monitor RPC call fails with a REPORT_NOT_FOUND
      """
      {
        "code": "REPORT_NOT_FOUND",
        "message": "Report not found."
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |

  Scenario: A report that is not ready is refused
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status  | prompt       | synthesis | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | pending | Read the mesh. |           |      |         |        |           | 2026-12-04T15:00:00+00:00 |
    When I call the RPC refine on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1",
        "instructions": "Check the gap on catalog."
      }
      """
    Then the kontiki-monitor RPC call fails with a REPORT_NOT_READY
      """
      {
        "code": "REPORT_NOT_READY",
        "message": "Report is not ready."
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status  | prompt       | synthesis | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | pending | Read the mesh. |           |      |         |        |           | 2026-12-04T15:00:00+00:00 |

  Scenario: Empty instructions are refused
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt       | synthesis        | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh. | Nothing to report. |      |         |        |           | 2026-12-04T15:00:00+00:00 |
    When I call the RPC refine on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1",
        "instructions": ""
      }
      """
    Then the kontiki-monitor RPC call fails with a EMPTY_INSTRUCTIONS
      """
      {
        "code": "EMPTY_INSTRUCTIONS",
        "message": "Instructions are empty."
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt       | synthesis        | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh. | Nothing to report. |      |         |        |           | 2026-12-04T15:00:00+00:00 |
