#!/usr/bin/env python3
# Print the live GitHub head commits for novamailinc/ANT, no shell quoting.
import json
import subprocess
import sys

result = subprocess.run(
    [
        "/opt/hatch/bin/github",
        "call-read-tool",
        "--name",
        "list_commits",
        "--arguments-json",
        '{"owner":"novamailinc","repo":"ANT"}',
    ],
    capture_output=True,
    text=True,
)
if result.returncode != 0:
    print("github call failed, exit code:", result.returncode)
    print(result.stdout)
    print(result.stderr, file=sys.stderr)
    sys.exit(result.returncode)
outer = json.loads(result.stdout)
text = outer["result"]["content"][0]["text"]
commits = json.loads(text)
for c in commits[:4]:
    print(c["sha"], "|", c["commit"]["message"], "|", c["commit"]["author"]["date"])
