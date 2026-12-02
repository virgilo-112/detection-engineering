# Description

This is a custom CI workflow to automatically test Wazuh threat detection quality before deploying to a SIEM production. It is designed to serve as a version-controlled source of truth for detection rules.

The workflow:
- Starts a fresh Wazuh Manager instance using Docker.
- Loads the detection rules and executes the detection tests.
- Reports whether each detection behaves as expected.
- Cleans up the temporary environment after testing.

The workflow verifies :
- statically : 
	- No rule ID duplication
	- Good XML syntax
- on the wazuh image with wazuh-logtest :
	- Alerts are triggered by malicious activity test events.
	- Alerts are not triggered by normal activity test events.

# Use

1. Write your detections in a XML file under rules/.
2. Add events representing malicious activity to a trigger.json file.
3. Add events representing normal activity (potential false positives) to a no_trigger.json file.
4. Create a JSON manifest describing your test as follows:

```
{ 
	"rule": "PATH_TO_XML_FILE", 
	"logtest_compatibility": "LOG_FORMAT", 
	"tests": [ 
		{ 
		"name": "Malicious activity execution", 
		"event_file": "trigger.json",
		"expected": "trigger" 
		}, 
		{ 
		"name": "Normal activity execution", 
		"event_file": "no_trigger.json", 
		"expected": "no_trigger" 
		} 
	] 
}
```

> trigger.json, no_trigger.json and test.json must be in the same directory. Ideally in tests/{windows, linux, network...}/DETECTION_NAME/

5. Run the tests using one of the following methods:

Push changes to automatically start the workflow with github actions.

OR input the manifest and run "Manual Detection Test" from github Actions.

OR run locally : `python -u scripts/run_test_suites.py --manifest PATH_TO_MANIFEST


### Supported log format :

| Mode                      | Purpose                                                                                              |
| ------------------------- | ---------------------------------------------------------------------------------------------------- |
| none                      | No logtest compatibility modification                                                                |
| windows_eventchannel_json | Configures Wazuh's Windows base rules to accept JSON-formatted events during `wazuh-logtest` testing |


