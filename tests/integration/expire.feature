@observer
Feature: A silent run expires
  In order to close a run whose session never returns
  As an operator
  I want the recover task to fail it after the timeout

  The timeout is 2 seconds and the recover task runs every second.
  A ready run stays ready.
  The journal table lists runs from oldest to newest. An empty cell is null.
  [RUN_ID] is the id of the run just published.
  [TIMESTAMP] is a present instant.
  [SINCE:24h] is the until of the same object minus twenty-four hours.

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
            filename: "[CURRENT_DIR]/observer-expire.log"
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
            run_timeout_seconds: 2
            recover_interval_seconds: 1
      """

  Scenario: A run with no reply expires
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When I call the RPC analyze on the kontiki-monitor with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "instructions": "Read the mesh."
      }
      """
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nRead the mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]"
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
    When 5 seconds have passed
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt       | synthesis | code    | message         | tokens | parent_id | created_at  |
      | [RUN_ID] | manual | group      | earth      | 24h    | [SINCE:24h] | [TIMESTAMP] | failed | Read the mesh. |           | EXPIRED | Run timed out.  |        |           | [TIMESTAMP] |

  Scenario: A ready run stays ready
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt       | synthesis        | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh. | Nothing to report. |      |         |        |           | 2026-12-04T15:00:00+00:00 |
    When 5 seconds have passed
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt       | synthesis        | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh. | Nothing to report. |      |         |        |           | 2026-12-04T15:00:00+00:00 |
