# Wazuh Detection Engineering

A detection engineering framework for developing, validating, and testing custom Wazuh detection rules through an automated CI pipeline.

The project focuses on **detection quality, reproducibility, and automated testing**. Custom rules are validated statically and then tested against representative event fixtures inside isolated Wazuh Manager instances.

## Objectives

- Develop and maintain custom Wazuh detection rules.
- Validate XML syntax and rule ID uniqueness.
- Test detection logic against positive and negative event fixtures.
- Run integration tests in isolated, reproducible Wazuh environments.
- Automatically validate changes through GitHub Actions.
- Establish a foundation for controlled promotion of validated detections to production.

## Architecture

The project separates detection development, automated testing, and production deployment.

```text
                 Detection Engineering
                          |
                          v
                  GitHub Repository
                          |
                    Pull Request
                          |
                          v
                 GitHub Actions CI
                          |
                +---------+---------+
                |                   |
                v                   v
          Static Validation   Integration Tests
                |                   |
          XML validation       Docker Compose
          Unique rule IDs      Isolated Wazuh
                               Manager per suite
                                    |
                              Candidate rules
                              Event fixtures
                                    |
                                    v
                            Wazuh Logtest
                                    |
                                    v
                             Test assertions
                                    |
                           PASS / FAIL results
```

### Test environments

The project uses three separate environments:

| Environment | Purpose | Lifecycle |
|---|---|---|
| Local staging | Interactive rule development and debugging | Persistent |
| CI staging | Automated integration testing | Ephemeral |
| Production | Operational detection and alert generation | Independently managed |

The CI environment starts a fresh Wazuh Manager container for each test suite. Candidate rules are loaded, the Manager is restarted, and all test cases in that suite are executed against the prepared instance.

After the suite finishes, the container and its associated Docker network are removed, including when tests fail.

The local persistent staging environment is independent of CI and production.

## Repository structure

```text
.
├── .github/
│   └── workflows/
│       ├── ci.yml
│       └── manual-detection-test.yml
│
├── rules/
│   ├── windows/
│   ├── linux/
│   └── network/
│
├── decoders/
│
├── tests/
│   ├── windows/
│   │   └── powershell_encoded_command/
│   │       ├── test.json
│   │       ├── trigger.json
│   │       └── no_trigger.json
│   ├── linux/
│   └── network/
│
├── scripts/
│   ├── validate_xml.py
│   └── run_test_suites.py
│
├── staging/
│   ├── compose.yaml
│   ├── compose.suite.yaml
│   └── scripts/
│       ├── prepare-suite.sh
│       └── test-event.sh
│
├── .gitignore
└── README.md
```

## CI pipeline

The GitHub Actions pipeline runs on pushes to `main` and pull requests targeting `main`.

### 1. Static validation

The static validation stage checks:

- XML syntax in `rules/` and `decoders/`.
- Presence of rule IDs.
- Duplicate rule IDs across the repository.

Run locally:

```bash
python scripts/validate_xml.py
```

### 2. Integration testing

The integration stage runs the detection test suites using `scripts/run_test_suites.py`.

For each suite, the runner:

1. Validates the suite manifest and event fixtures.
2. Creates an isolated Wazuh Manager using Docker Compose.
3. Waits for the Wazuh analysis engine to become ready.
4. Copies the candidate rule into the Manager.
5. Restarts the Manager to load the candidate rule.
6. Applies any required Logtest compatibility preparation.
7. Executes each event fixture using `wazuh-logtest`.
8. Compares actual detection behavior with expected results.
9. Restores temporary compatibility changes and removes the test environment.
10. Reports the final test results.

Run all suites locally:

```bash
python -u scripts/run_test_suites.py
```

Run a specific suite:

```bash
python -u scripts/run_test_suites.py \
  --manifest tests/windows/powershell_encoded_command/test.json
```

### 3. Manual test execution

A separate GitHub Actions workflow allows a specific detection suite to be executed manually using `workflow_dispatch`.

This is useful when validating a detection without running the entire test collection.

## Writing detection tests

Each detection test suite is self-contained and has its own manifest and event fixtures.

For example:

```text
tests/
└── windows/
    └── powershell_encoded_command/
        ├── test.json
        ├── trigger.json
        └── no_trigger.json
```

### Suite manifest

The `test.json` manifest defines the candidate rule, compatibility mode, and expected behavior of each test case. virgilo@archy ~/..../detection-engineering  main  bash -n staging/scripts/prepare-suite.sh staging/scripts/test-event.sh &&
python -m py_compile scripts/validate_xml.py scripts/run_test_suites.py &&
python scripts/validate_xml.py &&
git diff --check &&
python -u scripts/run_test_suites.py --manifest tests/windows/powershell_encoded_command/test.json
XML validation successful: 1 files checked.
Unique rule IDs: 1

============================================================
Test suite: tests/windows/powershell_encoded_command/test.json
============================================================
==> Starting isolated suite Manager
[+] up 2/2
 ✔ Network wazuh-suite-tests-windows-powershell-encoded-command-2b5191c7_default           Created                    0.0s
 ✔ Container wazuh-suite-tests-windows-powershell-encoded-command-2b5191c7-wazuh-staging-1 Started                    0.1s
==> Waiting for initial Wazuh Manager startup
Wazuh analysis engine is ready
==> Checking prerequisites
==> Windows EventChannel JSON compatibility selected
==> Deploying candidate rule
Successfully copied 399B (transferred 2.05kB) to 08d42818e77debfe788e3c60932df46ef70aceb26aa52ecabf28734f295562a5:/var/ossec/etc/rules/powershell.xml
==> Restarting staging Manager
2026/11/29 07:02:58 wazuh-modulesd:router: INFO: Loaded router module.
2026/11/29 07:02:58 wazuh-modulesd:content_manager: INFO: Loaded content_manager module.
2026/11/29 07:02:58 wazuh-modulesd:inventory-harvester: INFO: Loaded Inventory harvester module.
wazuh-clusterd not running...
Killing wazuh-modulesd...
Killing wazuh-monitord...
Killing wazuh-logcollector...
Killing wazuh-remoted...
Killing wazuh-syscheckd...
Killing wazuh-analysisd...
wazuh-maild not running...
Killing wazuh-execd...
Killing wazuh-db...
Killing wazuh-authd...
wazuh-agentlessd not running...
wazuh-integratord not running...
wazuh-csyslogd not running...
Killing wazuh-apid...
Wazuh v4.14.9 Stopped
Starting Wazuh v4.14.9...
Started wazuh-apid...
Started wazuh-csyslogd...
2026/11/29 07:03:06 wazuh-integratord: INFO: Remote integrations not configured. Clean exit.
Started wazuh-integratord...
Started wazuh-agentlessd...
Started wazuh-authd...
Started wazuh-db...
Started wazuh-execd...
Started wazuh-analysisd...
Started wazuh-syscheckd...
Started wazuh-remoted...
Started wazuh-logcollector...
Started wazuh-monitord...
2026/11/29 07:03:09 wazuh-modulesd:router: INFO: Loaded router module.
2026/11/29 07:03:09 wazuh-modulesd:content_manager: INFO: Loaded content_manager module.
2026/11/29 07:03:09 wazuh-modulesd:inventory-harvester: INFO: Loaded Inventory harvester module.
Started wazuh-modulesd...
Completed.
==> Waiting for Wazuh analysis engine
Wazuh analysis engine is ready
==> Preparing EventChannel-compatible Logtest
[PASS] Suite Manager prepared

--- Encoded PowerShell commands (1 event(s)) ---

Event 1/1
==> Checking prerequisites
==> Extracting rule IDs
Rules under test: 100100
Expected behavior: trigger
==> Running detection test
Starting wazuh-logtest v4.14.9
Type one log per line


**Phase 1: Completed pre-decoding.
        full event: '{"win": {"system": {"providerName": "Microsoft-Windows-Sysmon", "eventID": "1", "channel": "Microsoft-Windows-Sysmon/Operational", "severityValue": "INFORMATION"}, "eventdata": {"image": "C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe", "commandLine": "powershell.exe -NoProfile -EncodedCommand SQBFAFgA", "user": "DESKTOP\\test"}}}'

**Phase 2: Completed decoding.
        name: 'json'
        win.eventdata.commandLine: 'powershell.exe -NoProfile -EncodedCommand SQBFAFgA'
        win.eventdata.image: 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
        win.eventdata.user: 'DESKTOP\test'
        win.system.channel: 'Microsoft-Windows-Sysmon/Operational'
        win.system.eventID: '1'
        win.system.providerName: 'Microsoft-Windows-Sysmon'
        win.system.severityValue: 'INFORMATION'

**Phase 3: Completed filtering (rules).
        id: '100100'
        level: '12'
        description: '       PowerShell execution with an encoded command
    '
        groups: '['windows', 'powershell', 'attack.execution']'
        firedtimes: '1'
        mail: 'True'
        mitre.id: '['T1059.001']'
        mitre.tactic: '['Execution']'
        mitre.technique: '['PowerShell']'
**Alert to be generated.

========== DETECTION TEST RESULT ==========
Rule file:       rules/windows/powershell.xml
Rule IDs:        100100
Expected:        trigger
Actual:          trigger
Matched rule:    100100
Alert level:     12
Verdict:         PASS
===========================================
[PASS] Detection behavior matches expectations

--- Normal PowerShell execution (1 event(s)) ---

Event 1/1
==> Checking prerequisites
==> Extracting rule IDs
Rules under test: 100100
Expected behavior: no_trigger
==> Running detection test
Starting wazuh-logtest v4.14.9
Type one log per line


**Phase 1: Completed pre-decoding.

**Phase 2: Completed decoding.
        name: 'json'
        win.eventdata.commandLine: 'powershell.exe -NoProfile -Command Get-Process'
        win.eventdata.image: 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
        win.system.channel: 'Microsoft-Windows-Sysmon/Operational'
        win.system.eventID: '1'
        win.system.providerName: 'Microsoft-Windows-Sysmon'
        win.system.severityValue: 'INFORMATION'

**Phase 3: Completed filtering (rules).
        id: '61603'
        level: '0'
        description: 'Sysmon - Event 1: Process creation '
        groups: '['windows', 'sysmon', 'sysmon_event1']'
        firedtimes: '1'
        mail: 'False'

========== DETECTION TEST RESULT ==========
Rule file:       rules/windows/powershell.xml
Rule IDs:        100100
Expected:        no_trigger
Actual:          no_trigger
Matched rule:    None
Alert level:     N/A
Verdict:         PASS
===========================================
[PASS] Detection behavior matches expectations

==> Cleaning up suite Manager
[+] down 2/2
 ✔ Container wazuh-suite-tests-windows-powershell-encoded-command-2b5191c7-wazuh-staging-1 Removed                    4.6s
 ✔ Network wazuh-suite-tests-windows-powershell-encoded-command-2b5191c7_default           Removed                    0.2s

============================================================
DETECTION TEST SUITE SUMMARY
============================================================
[PASS] tests/windows/powershell_encoded_command/test.json :: Encoded PowerShell commands — event 1
[PASS] tests/windows/powershell_encoded_command/test.json :: Normal PowerShell execution — event 1
------------------------------------------------------------
Total: 2 | Passed: 2 | Failed: 0
============================================================

```json
{
  "rule": "rules/windows/powershell.xml",
  "logtest_compatibility": "windows_eventchannel_json",
  "tests": [
    {
      "name": "Encoded PowerShell commands",
      "event_file": "trigger.json",
      "expected": "trigger"
    },
    {
      "name": "Normal PowerShell execution",
      "event_file": "no_trigger.json",
      "expected": "no_trigger"
    }
  ]
}
```

Supported compatibility modes:

| Mode | Purpose |
|---|---|
| `none` | No Logtest compatibility modifications |
| `windows_eventchannel_json` | Adapts the Windows EventChannel base rule for JSON-based Logtest fixtures |

The compatibility adjustment is applied only inside the isolated test Manager and restored during cleanup.

### Positive and negative testing

Each suite should include both positive and negative test cases whenever applicable.

- **Positive test (`trigger`)**: the event is expected to match at least one rule defined in the candidate rule file.
- **Negative test (`no_trigger`)**: the event must not match any rule defined in the candidate rule file.

This helps detect both missed detections and unintended matches.

## Current detection coverage

### Windows

| Detection | Technique | Expected behavior |
|---|---|---|
| PowerShell encoded command | MITRE ATT&CK T1059.001 | Trigger |
| Normal PowerShell execution | — | No trigger |

The initial PowerShell detection identifies process creation events containing `EncodedCommand` in the command line.

Custom rule ID: `100100`

MITRE ATT&CK: [T1059.001 – PowerShell](https://attack.mitre.org/techniques/T1059/001/)

Additional Windows, Linux, and network detections can be added as the test library grows.

## Technology stack

- **SIEM:** Wazuh 4.14.9
- **Detection logic:** Wazuh XML rules and decoders
- **Integration testing:** Wazuh Logtest
- **Test environments:** Docker and Docker Compose
- **Automation:** Python and Bash
- **CI/CD:** GitHub Actions
- **Detection framework:** MITRE ATT&CK

## Design considerations

### Isolated test environments

Integration tests do not run against the production Wazuh Manager. Each suite uses a disposable environment, preventing test configuration and candidate rules from affecting production.

### Reproducibility

Test fixtures and expected outcomes are version-controlled alongside detection rules. This makes detection behavior easier to review, reproduce, and regression-test.

### Independent test suites

Each manifest represents an independent test suite. This allows detections to be developed and tested incrementally without requiring a single shared test environment.

### Current testing limitations

The current framework executes each fixture through a separate `wazuh-logtest` invocation. It is designed primarily for independent event-based detections.

Stateful or correlation-based detections requiring multiple events in a shared analysis context will need additional testing mechanisms.

## Roadmap

- [ ] Expand Windows detection coverage.
- [ ] Add Linux detection rules and fixtures.
- [ ] Add network detection rules and fixtures.
- [ ] Introduce decoder-specific integration tests.
- [ ] Add MITRE ATT&CK metadata validation.
- [ ] Improve detection test reporting.
- [ ] Add support for stateful and correlation-based detections.
- [ ] Implement controlled promotion of validated detections to production.

---

**Disclaimer:** This repository contains detection engineering content and automated testing infrastructure. Production deployment is managed separately from the public detection development repository.