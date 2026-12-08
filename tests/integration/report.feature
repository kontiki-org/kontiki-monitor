@observer
Feature: A finished run is a report
  In order to read the synthesis of a reading
  As an operator
  I want the journal to keep the reply of kontiki-ai on that run

  The journal table lists runs from oldest to newest. An empty cell is null.
  [RUN_ID] is the id of the run just published.
  [TIMESTAMP] is a present instant.
  [SINCE:24h] is the until of the same object minus twenty-four hours.
  The journal stores the instructions of the call and the token total of the
  reply. The preamble is not stored.
  A failed reply stores its code and leaves the synthesis empty. An empty
  synthesis is stored as failed. A reply that arrives after the run is ready
  leaves the row unchanged.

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
            filename: "[CURRENT_DIR]/observer-report.log"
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

  Scenario: A completed manual run stores the prompt and the synthesis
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
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Earth kept pace. No data gap."
        },
        "usage": {
          "tokens": {
            "total": 18420
          }
        }
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt       | synthesis                                      | code | message | tokens | parent_id | created_at  |
      | [RUN_ID] | manual | group      | earth      | 24h    | [SINCE:24h] | [TIMESTAMP] | ready  | Read the mesh. | Earth kept pace. No data gap. |      |         | 18420  |           | [TIMESTAMP] |

  Scenario: A reply after the run is ready leaves the row unchanged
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
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Earth kept pace. No data gap."
        },
        "usage": {
          "tokens": {
            "total": 18420
          }
        }
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt         | synthesis                 | code | message | tokens | parent_id | created_at  |
      | [RUN_ID] | manual | group      | earth      | 24h    | [SINCE:24h] | [TIMESTAMP] | ready  | Read the mesh. | Earth kept pace. No data gap. |      |         | 18420  |           | [TIMESTAMP] |
    When kontiki-ai returns the ai.run.failed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt         | synthesis                 | code | message | tokens | parent_id | created_at  |
      | [RUN_ID] | manual | group      | earth      | 24h    | [SINCE:24h] | [TIMESTAMP] | ready  | Read the mesh. | Earth kept pace. No data gap. |      |         | 18420  |           | [TIMESTAMP] |

  Scenario: An AI failure stores the code and leaves the synthesis empty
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
    When kontiki-ai returns the ai.run.failed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt       | synthesis | code            | message                       | tokens | parent_id | created_at  |
      | [RUN_ID] | manual | group      | earth      | 24h    | [SINCE:24h] | [TIMESTAMP] | failed | Read the mesh. |           | MAX_RUN_SECONDS | Run time limit exceeded: 180s |        |           | [TIMESTAMP] |

  Scenario: An empty synthesis fails the run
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
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": ""
        }
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt       | synthesis | code             | message              | tokens | parent_id | created_at  |
      | [RUN_ID] | manual | group      | earth      | 24h    | [SINCE:24h] | [TIMESTAMP] | failed | Read the mesh. |           | UNUSABLE_RESULT  | Synthesis is empty.  |        |           | [TIMESTAMP] |
