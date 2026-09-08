"""Write the same deployable-input fingerprint used by release packaging."""
import json
import sys
from pathlib import Path
from content_manifest import build_manifest

if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    Path(sys.argv[1]).write_text(json.dumps(build_manifest(root), sort_keys=True) + "\n")
