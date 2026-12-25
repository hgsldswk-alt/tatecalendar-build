"""Name the UI-test attachments after their shot names (xcresulttool exports random file names)."""
import json
import pathlib
import re
import shutil
import subprocess
import sys

result, output = sys.argv[1:3]
folder = pathlib.Path(output)
folder.mkdir(parents=True, exist_ok=True)
subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", result,
                "--output-path", str(folder)], check=True)

shot_name = re.compile(r"^((?:store|flow)-[A-Za-z0-9-]+?)(?=[_.]|$)")
named = set()
for test in json.loads((folder / "manifest.json").read_text(encoding="utf-8")):
    for attachment in test["attachments"]:
        match = shot_name.match(attachment.get("suggestedHumanReadableName", ""))
        source = folder / attachment["exportedFileName"]
        if match and source.suffix.lower() == ".png":
            shutil.move(source, folder / (match[1] + ".png"))
            named.add(match[1])
if not named:
    sys.exit("no UI screenshots were exported")
print(f"{len(named)} screenshots: {', '.join(sorted(named))}")
