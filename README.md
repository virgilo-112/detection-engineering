# Description

This is a custom CI workflow to automatically test Wazuh threat detection quality before deploying to a SIEM production.

The workflow deploy a fresh Wazuh image from docker, test the detection and give the positive or negative outcome, cleanup the image.

The workflow verifies :
- statically : 
	- Rule ID duplication
	- XML syntax
- on the wazuh image with wazuh-logtest :
	- Triggers on malicious activity set of logs
	- No trigger on regular activity set of logs

# Use

1. Write your detections in a XML file.
2. Put malicious activity set of logs in a trigger.json file
3. Put regular activity set of logs in a no_trigger.json file
4. Write your manifest in a json file as follows:

```
{ 
	"rule": "PATH_TO_XML_FILE", 
	"logtest_compatibility": "LOG_FORMAT", 
	"tests": [ 
		{ 
		"name": "Malicious activity execution", 
		"event_file": "trigger.json", "expected": "trigger" 
		}, 
		{ 
		"name": "Normal activity execution", 
		"event_file": "no_trigger.json", 
		"expected": "no_trigger" 
		} 
	] 
}
```

5. 
Push changes to automatically start the workflow with github actions.

OR input the manifest and run "Manual Detection Test" from github Actions.

OR run locally : `python -u scripts/run_test_suites.py --manifest PATH_TO_MANIFEST


### Supported log format :

| Mode                      | Purpose                                                                                              |
| ------------------------- | ---------------------------------------------------------------------------------------------------- |
| none                      | No logtest compatibility modification                                                                |
| windows_eventchannel_json | Configures Wazuh's Windows base rules to accept JSON-formatted events during `wazuh-logtest` testing |


