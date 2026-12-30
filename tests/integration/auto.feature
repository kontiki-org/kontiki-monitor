@observer
Feature: The auto reading follows the cron

  Background:
    Given the file "[CURRENT_DIR]/prompts/reading.md" contains
      """
      Read the mesh.
      """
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
            filename: "[CURRENT_DIR]/observer-auto.log"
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
            auto:
              scheduled:
                cron: "* * * * *"
                prompt: "[CURRENT_DIR]/prompts/reading.md"
      """

  Scenario: The cron records an auto reading
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When 70 seconds have passed
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nRead the mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": "[TIMESTAMP]",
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
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Nothing to report."
        }
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at    | until_at    | status | prompt       | synthesis        | code | message | tokens | parent_id | created_at  |
      | [RUN_ID] | auto   | system     |            |        | [TIMESTAMP] | [TIMESTAMP] | ready  | Read the mesh. | Nothing to report. |      |         |        |           | [TIMESTAMP] |
