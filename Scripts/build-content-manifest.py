"""Hash deployable game content independently of checkout path, date and import caches."""
import hashlib,json,sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
def digest(paths):
    result=hashlib.sha256()
    for path in sorted(paths):
        result.update(path.relative_to(root).as_posix().encode()+b'\0');result.update(path.read_bytes())
    return result.hexdigest()
rules=list((root/'Sources/Game').glob('*.swift')) + [root/'Sources/Renderer/Battlefield3DCamera.swift']
content=rules+list((root/'Sources/Godot').glob('*.swift'))
content += [root/'GodotGame/project.godot', root/'GodotGame/export_presets.cfg']
content += [p for p in (root/'GodotGame').rglob('*') if p.is_file() and '.godot' not in p.parts and 'tests' not in p.parts and p.suffix in {'.gd','.gdshader','.tscn','.scn','.tres','.png','.wav','.json'} and p.name!='validation.json']
Path(sys.argv[1]).write_text(json.dumps({'contentHash':digest(content),'rulesHash':digest(rules)},sort_keys=True)+'\n')
