
#!/usr/bin/env python3

import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from collections import defaultdict

DIRECTORIES = ["rules", "decoders"]

def main():
    xml_files = []

    for directory in DIRECTORIES:
        path = Path(directory)
        if path.exists():
            xml_files.extend(path.rglob("*.xml"))

    if not xml_files:
        print("No XML files found.")
        return 0

    errors = []
    rule_ids = defaultdict(list)

    for file in sorted(xml_files):
        try:
            tree = ET.parse(file)
            root = tree.getroot()
        except ET.ParseError as error:
            errors.append(f"{file}: Invalid XML: {error}")
            continue

        for rule in root.iter("rule"):
            rule_id = rule.get("id")

            if not rule_id:
                errors.append(f"{file}: Rule without an ID")
                continue

            rule_ids[rule_id].append(str(file))

    for rule_id, files in rule_ids.items():
        if len(files) > 1:
            errors.append(
                f"Duplicate rule ID {rule_id}: {', '.join(files)}"
            )

    if errors:
        print("\nValidation failed:\n")
        for error in errors:
            print(f"  [ERROR] {error}")
        return 1

    print(f"XML validation successful: {len(xml_files)} files checked.")
    print(f"Unique rule IDs: {len(rule_ids)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())