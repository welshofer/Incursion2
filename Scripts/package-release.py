"""Export, stage and optionally sign a release-runtime app. Never edits the build input.

local: ad-hoc internal verification, no claimed distribution readiness.
direct: Developer ID + notarization; solo only (Apple excludes Game Center).
testflight: Apple Distribution + Game Center profile; package for Transporter.
Credentials remain in Keychain; this tool accepts names and profile paths only.
"""
import argparse,json,plistlib,shutil,subprocess,tempfile
from pathlib import Path
from release_metadata import project_versions, validate_versions
p=argparse.ArgumentParser();p.add_argument('--channel',choices=['local','direct','testflight'],default='local');p.add_argument('--identity');p.add_argument('--installer-identity');p.add_argument('--profile',type=Path);p.add_argument('--notary-profile');p.add_argument('--app',type=Path);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[1];out=a.output.resolve()
if out.exists():raise SystemExit('Choose a new output directory; existing builds are preserved.')
if a.channel!='local' and not a.identity:raise SystemExit('A signing identity name is required for distribution.')
if a.channel=='direct' and (not a.identity.startswith('Developer ID Application:') or not a.notary_profile):raise SystemExit('Direct distribution needs Developer ID Application and a Keychain notary profile.')
if a.channel=='testflight' and (not a.profile or not a.installer_identity):raise SystemExit('TestFlight needs a Game Center distribution profile and an installer signing identity.')
def run(*args,**kwargs):return subprocess.run([str(x) for x in args],check=True,**kwargs)
run(root/'Scripts/install-godot-templates.sh')
source=(a.app or root/'DerivedData/Build/Products/Release/Incursion2.app').resolve()
if not source.exists():raise SystemExit('Build Release first with Scripts/build-godot-app.sh.')
try:
    release_versions=validate_versions(source,project_versions(root))
except ValueError as error:
    raise SystemExit(str(error)) from error
with tempfile.TemporaryDirectory(prefix='incursion-manifest-') as td:
    current=Path(td)/'manifest.json';run('python3',root/'Scripts/build-content-manifest.py',current)
    if json.loads(current.read_text())!=json.loads((source/'Contents/Resources/content-manifest.json').read_text()):
        raise SystemExit('Release build content is stale. Rebuild before packaging.')
out.mkdir(parents=True);app=out/'Incursion2.app';shutil.copytree(source,app)
resources=app/'Contents/Resources';helper=resources/'GodotRuntime/Godot.app'
run(root/'Benchmarks/.tools/Godot.app/Contents/MacOS/Godot','--headless','--path',root/'GodotGame','--export-pack','macOS Runtime',out/'battlefield.pck')
(helper/'Contents/Resources').mkdir(exist_ok=True)
shutil.copy2(out/'battlefield.pck',helper/'Contents/Resources/Godot.pck')
# Swift loads the authored maps too; keep only these data files outside the PCK.
map_copy=out/'maps';shutil.copytree(resources/'GodotGame/maps',map_copy)
shutil.copytree(resources/'GodotGame/licenses',resources/'GodotLicenses',dirs_exist_ok=True)
shutil.rmtree(resources/'GodotGame');(resources/'GodotGame').mkdir();shutil.copytree(map_copy,resources/'GodotGame/maps')
shutil.copy2(root/'Benchmarks/.tools/macos_template.app/Contents/MacOS/godot_macos_release.universal',helper/'Contents/MacOS/Godot')
info_path=app/'Contents/Info.plist';info=plistlib.loads(info_path.read_bytes());info['IncursionDistributionChannel']=a.channel;info_path.write_bytes(plistlib.dumps(info))
identity=a.identity or '-';options=['--force','--sign',identity]
if a.channel!='local':options+=['--timestamp','--options','runtime']
helper_entitlements=root/'Distribution/Helper.entitlements' if a.channel=='testflight' else root/'Distribution/Runtime.entitlements'
parent_entitlements=root/'Distribution/GameCenter.entitlements' if a.channel=='testflight' else root/'Distribution/Runtime.entitlements'
if a.channel=='testflight':
    with tempfile.TemporaryDirectory(prefix='incursion-profile-') as td:
        decoded=Path(td)/'profile.plist'
        run('security','cms','-D','-i',a.profile,'-o',decoded)
        profile=plistlib.loads(decoded.read_bytes());ent=profile.get('Entitlements',{})
        app_id=ent.get('com.apple.application-identifier',ent.get('application-identifier',''))
        if not app_id.endswith('.com.welshofer.incursion2') or not ent.get('com.apple.developer.game-center'):
            raise SystemExit('Profile must authorize this Incursion 2 App ID and Game Center.')
        if ent.get('get-task-allow') or ent.get('com.apple.security.get-task-allow') or profile.get('ProvisionedDevices'):
            raise SystemExit('Choose an App Store distribution profile, not a development profile.')
        requested=plistlib.loads(parent_entitlements.read_bytes())
        for key in ['com.apple.application-identifier','application-identifier','com.apple.developer.team-identifier','keychain-access-groups']:
            if key in ent:requested[key]=ent[key]
        parent_entitlements=out/'signed-entitlements.plist';parent_entitlements.write_bytes(plistlib.dumps(requested))
    shutil.copy2(a.profile,app/'Contents/embedded.provisionprofile')
run('codesign',*options,'--entitlements',helper_entitlements,helper)
run('codesign',*options,'--entitlements',parent_entitlements,app)
run('codesign','--verify','--deep','--strict','--verbose=2',app)
if a.channel=='direct':
    submission=out/'notary-submission.zip';run('ditto','-c','-k','--keepParent',app,submission)
    result=run('xcrun','notarytool','submit',submission,'--keychain-profile',a.notary_profile,'--wait','--output-format','json',capture_output=True,text=True)
    (out/'notarization.json').write_text(result.stdout)
    if json.loads(result.stdout).get('status')!='Accepted':raise SystemExit('Notarization was not accepted. See notarization.json.')
    run('xcrun','stapler','staple',app);run('xcrun','stapler','validate',app);run('spctl','--assess','--type','execute','--verbose=2',app)
if a.channel=='testflight':
    run('productbuild','--component',app,'/Applications','--sign',a.installer_identity,out/'Incursion2.pkg')
else:run('ditto','-c','-k','--keepParent',app,out/'Incursion2.zip')
(out/'receipt.json').write_text(json.dumps({'channel':a.channel,'identity':identity,'godot':'4.7.2 release template','notarized':a.channel=='direct','game_center':a.channel=='testflight','versions':validate_versions(app,release_versions),'content_manifest':json.loads((resources/'content-manifest.json').read_text())},indent=2)+'\n')
print(app)
