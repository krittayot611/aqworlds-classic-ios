#!/usr/bin/env python3
"""Verify the native gutter background alongside the actual AIR game in iOS Simulator."""
import argparse
import json
import os
from pathlib import Path
import plistlib
import secrets
import subprocess
import tempfile
import time
from cloud_build import prepare_packaging_identity


def map_observations(log, expected):
    if 'MAP_ERROR ' in log or 'Map reader unavailable:' in log:
        raise RuntimeError('Map reader failed:\n' + log[-3000:])
    live = [json.loads(line.split('MAP_LIVE ', 1)[1]) for line in log.splitlines() if 'MAP_LIVE ' in line]
    samples = [json.loads(line.split('MAP_SAMPLE ', 1)[1]) for line in log.splitlines() if 'MAP_SAMPLE ' in line]
    if len(samples) < 3 or any(marker not in log for marker in ('BOT_CHECK passed:', 'PROFILE_CHECK passed:', 'RULE_CHECK passed:', 'STEP_CHECK passed:', 'MAP_TOOLS_CHECK passed:', 'TIMING_CHECK passed:', 'JUMP_CHECK passed:')):
        return None
    if len(live) != 1 or (live[0] is not None and not isinstance(live[0], str)) or samples != [*expected, None]:
        raise RuntimeError(f'Incorrect map readings: live={live!r}, samples={samples!r}')
    return {'client_attached': True, 'client_map_at_startup': live[0], 'fixture_readings': samples,
            'bot_drawer_layout_and_controls': True, 'skill_rotation_fixture': True,
            'account_bags_profile_storage_and_editor': True, 'device_shared_sets_and_marks': True,
            'conditional_skill_fixture': True,
            'right_edge_phone_and_tablet': True, 'inclusive_resource_and_party_rules': True, 'named_aura_stacks': True,
            'cooldown_switch_and_new_step_defaults': True, 'swipe_delete_skill_rows': True, 'neutral_stop_controls': True,
            'target_reset_and_skill_timing': True, 'bookmark_pad_correction': True,
            'centered_game_with_tools_open_or_closed': True, 'no_same_instance_rejoin': True, 'quiet_map_travel': True,
            'independent_map_controls': True, 'one_tap_remote_spawn_fixture': True,
            'balanced_right_controls': True, 'mob_travel_without_combat': True,
            'online_map_transition_tested': False, 'physical_device_tested': False}


def run(*command, **kwargs):
    return subprocess.run([str(c) for c in command], check=True, **kwargs)


def build_panel_probe(root, directory, platform_sdk):
    probe = directory / 'PanelProbe.app'
    probe.mkdir()
    (probe / 'Info.plist').write_bytes(plistlib.dumps({
        'CFBundleIdentifier': 'com.personal.aqwpanelprobe', 'CFBundleExecutable': 'PanelProbe',
        'CFBundleName': 'PanelProbe', 'CFBundlePackageType': 'APPL', 'CFBundleVersion': '1',
        'CFBundleShortVersionString': '1', 'UIDeviceFamily': [1, 2], 'MinimumOSVersion': '15.0',
        'UILaunchScreen': {}, 'UIRequiresFullScreen': True,
        'UISupportedInterfaceOrientations': ['UIInterfaceOrientationLandscapeRight', 'UIInterfaceOrientationLandscapeLeft'],
    }))
    from platform import machine
    sources = [root / 'native' / name for name in ('MapPanelProbe.m', 'BotDrawer.m', 'SkillEditor.m', 'SkillSets.m')]
    run('xcrun', 'clang', '-fobjc-arc', '-fmodules', '-isysroot', platform_sdk,
        '-target', f'{machine()}-apple-ios15.0-simulator', *sources, '-framework', 'Foundation',
        '-framework', 'UIKit', '-framework', 'QuartzCore', '-framework', 'CoreGraphics', '-o', probe / 'PanelProbe')
    run('codesign', '--force', '--sign', '-', probe)
    return probe


def check_panel_openings(udid, probe, output):
    identifier = 'com.personal.aqwpanelprobe'
    run('xcrun', 'simctl', 'install', udid, probe, timeout=90)
    data = subprocess.check_output(['xcrun', 'simctl', 'get_app_container', udid, identifier, 'data'],
                                   text=True, timeout=30).strip()
    report = Path(data) / 'Documents/map-panels.json'
    report.unlink(missing_ok=True)
    # SpringBoard can still be starting after the installer becomes available.
    # A delayed launch acknowledgement should not discard a completed report.
    launch = None
    next_attempt = 0
    try:
        deadline = time.monotonic() + 420
        while time.monotonic() < deadline:
            if report.exists():
                readings = json.loads(report.read_text())
                (output / report.name).write_bytes(report.read_bytes())
                if ([x['panel'] for x in readings] != ['mobs','marks','mobs','marks']
                        or not all(x['passed'] for x in readings)):
                    raise RuntimeError('Popover transition check failed: ' + str(readings))
                print('Mobs and Marks each opened twice with one fade per opening.', flush=True)
                return
            if (launch is None or launch.poll() not in (None, 0)) and time.monotonic() >= next_attempt:
                launch = subprocess.Popen(['xcrun', 'simctl', 'launch', udid, identifier])
                next_attempt = time.monotonic() + 10
            time.sleep(.25)
        raise RuntimeError('The popover transition probe did not return frame samples.')
    finally:
        if launch and launch.poll() is None:
            launch.kill()
            launch.wait()
        try:
            subprocess.run(['xcrun', 'simctl', 'terminate', udid, identifier], timeout=30, check=False)
        except subprocess.TimeoutExpired:
            print('Simulator did not acknowledge termination of the panel probe.', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--map-runtime', type=Path, help='Run the AIR/C# map check in the game app')
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    sdk = args.sdk.resolve()
    output = root / 'output/native'
    output.mkdir(parents=True, exist_ok=True)
    platform_sdk = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], text=True).strip()
    groups = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'devices', 'available', '--json'], text=True))['devices']
    choices = [d for group in groups.values() for d in group if d.get('isAvailable') and d['name'].startswith('iPhone')]
    requested = os.environ.get('AQW_SIMULATOR_UDID')
    tablet_runtime = None
    if args.map_runtime and not requested:
        from experimental.SkuaMobile.run_ios_check import choose_phone, version
        runtimes = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'runtimes', '-j'], text=True))
        sdk_version = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-version'], text=True).strip()
        phone = choose_phone(groups, runtimes['runtimes'], sdk_version)
        tablet_runtime = phone['runtime']
        if os.environ.get('GITHUB_ACTIONS'):
            # Exercise two supported UIKit versions. The newest phone runtime on
            # the hosted runner repeatedly stalled before launching the test app.
            older = [r for r in runtimes['runtimes']
                     if r.get('isAvailable') and '.iOS-' in r['identifier']
                     and version(r['version'])[0] < phone['runtimeVersion'][0]
                     and any(d.get('isAvailable') and d['name'].startswith('iPhone')
                             for d in groups.get(r['identifier'], []))]
            if older:
                phone = choose_phone(groups, older, sdk_version)
        requested = phone['udid']
    if requested: choices = [d for d in choices if d['udid'] == requested]
    if not choices: raise RuntimeError('The requested iPhone simulator is not available.')
    choices.sort(key=lambda d: (d['state'] != 'Booted', d['name']))
    devices = [choices[0]]
    if args.map_runtime:
        runtime = tablet_runtime or next(key for key, names in groups.items() if any(d['udid'] == choices[0]['udid'] for d in names))
        tablets = [d for d in groups[runtime] if d.get('isAvailable') and d['name'].startswith('iPad')]
        if not tablets:
            raise RuntimeError('No iPad is available on the selected iOS simulator runtime.')
        devices.append(min(tablets, key=lambda d: (d['state'] != 'Booted', '11-inch' not in d['name'], d['name'])))
    with tempfile.TemporaryDirectory(prefix='aqw-margins-simulator-') as temporary:
        directory = Path(temporary)
        password = secrets.token_urlsafe(24)
        if os.environ.get('GITHUB_ACTIONS'): print('::add-mask::' + password, flush=True)
        p12, profile = prepare_packaging_identity(directory, password)
        expected = None
        if args.map_runtime:
            expected = ['map-' + secrets.token_hex(6), 'map-' + secrets.token_hex(6)]
            smoke_config = directory / 'aqw-map-check.json'
            smoke_config.write_text(json.dumps(expected), encoding='ascii')
        else:
            smoke_config = directory / 'aqw-simulator-smoke.txt'
            smoke_config.write_text('Assets_20260702.swf', encoding='ascii')
        ipa = directory / 'simulator.ipa'
        run('java', '-Xmx2048m', '-jar', sdk / 'lib/adt.jar', '-cfg', root / 'adt.cfg',
            '-package', '-target', 'ipa-test-interpreter-simulator',
            '-storetype', 'pkcs12', '-keystore', p12,
            '-storepass', password, '-provisioning-profile', profile, ipa, root / 'build/Probe-app.xml',
            '-platformsdk', platform_sdk, '-extdir', root / 'build/extensions', '-C', root / 'build', 'Probe.swf', 'icons', 'Background.jpg',
            '-C', directory, smoke_config.name)
        run('ditto', '-x', '-k', ipa, directory / 'unpacked')
        app, = (directory / 'unpacked/Payload').glob('*.app')
        info = plistlib.loads((app / 'Info.plist').read_bytes()); bundle_id = info['CFBundleIdentifier']
        (app / 'embedded.mobileprovision').unlink(missing_ok=True)
        if args.map_runtime:
            from experimental.SkuaMobile.NativeHost.map_payload import embed
            embed(args.map_runtime, app, simulator=True)
        run('codesign', '--force', '--sign', '-', app)
        probe = build_panel_probe(root, directory, platform_sdk) if args.map_runtime else None
        failures = []
        for device in devices:
            is_tablet = device['name'].startswith('iPad')
            folder = output / 'ipad' if is_tablet else output
            folder.mkdir(parents=True, exist_ok=True)
            disposable = bool(os.environ.get('GITHUB_ACTIONS')) and not os.environ.get('AQW_SIMULATOR_UDID')
            if disposable:
                # Runner images can contain a preconfigured device stuck in data migration.
                runtime_id = next(key for key, group in groups.items() if any(d['udid'] == device['udid'] for d in group))
                udid = subprocess.check_output(['xcrun', 'simctl', 'create', 'AQW ' + device['name'],
                                                device['deviceTypeIdentifier'], runtime_id], text=True).strip()
                device = dict(device, udid=udid, state='Shutdown')
            try:
                check_device(device, folder, app, bundle_id, expected, probe)
            except (RuntimeError, subprocess.SubprocessError) as error:
                failures.append(f"{device['name']}: {error}")
                print(failures[-1], flush=True)
            finally:
                if disposable:
                    subprocess.run(['xcrun', 'simctl', 'delete', device['udid']], check=False, timeout=90)
                elif args.map_runtime and device['state'] != 'Booted':
                    subprocess.run(['xcrun', 'simctl', 'shutdown', device['udid']], check=False, timeout=90)
        if failures:
            raise RuntimeError('\n'.join(failures))


def capture_drawer_states(udid, bundle_id, marker, output, expected):
    run('xcrun', 'simctl', 'io', udid, 'screenshot', output / 'tools-open.png')
    run('xcrun', 'simctl', 'terminate', udid, bundle_id)
    marker.unlink(missing_ok=True)
    run('xcrun', 'simctl', 'launch', udid, bundle_id, '--aqw-preview-closed', timeout=90)
    deadline = time.monotonic() + 150
    while time.monotonic() < deadline:
        log = marker.read_text() if marker.exists() else ''
        if map_observations(log, expected):
            run('xcrun', 'simctl', 'io', udid, 'screenshot', output / 'tools-closed.png')
            return
        if 'Load failed (' in log:
            raise RuntimeError('Could not capture the collapsed game view: ' + log[-1800:])
        time.sleep(1)
    raise RuntimeError('The collapsed simulator view did not finish loading.')

def check_device(device, output, app, bundle_id, expected, probe):
    udid = device['udid']
    print('Starting native-background check on ' + device['name'], flush=True)
    if device['state'] != 'Booted': run('xcrun', 'simctl', 'boot', udid, timeout=120)
    # Installation is the first service this test needs. Wait for that service
    # directly rather than blocking on unrelated system-app migration.
    deadline = time.monotonic() + 540
    while True:
        try:
            run('xcrun', 'simctl', 'install', udid, app, timeout=90)
            break
        except (subprocess.TimeoutExpired, subprocess.CalledProcessError):
            if time.monotonic() >= deadline: raise
            time.sleep(5)
    if probe:
        check_panel_openings(udid, probe, output)
    data = Path(subprocess.check_output(['xcrun', 'simctl', 'get_app_container', udid, bundle_id, 'data'],
                                       text=True, timeout=30).strip())
    marker = data / 'Documents/aqw-startup.log'; marker.unlink(missing_ok=True)
    run('xcrun', 'simctl', 'launch', udid, bundle_id, timeout=90)
    try:
        deadline = time.monotonic() + (180 if expected else 100)
        while time.monotonic() < deadline:
            text = marker.read_text() if marker.exists() else ''
            if 'Load failed (' in text: raise RuntimeError('Game startup failed in iOS Simulator:\n' + text[-2400:])
            if expected:
                evidence = map_observations(text, expected)
                if evidence:
                    capture_drawer_states(udid, bundle_id, marker, output, expected)
                    evidence['device'] = device['name']
                    for name in ('condition-editor', 'skill-options', 'running-controls', 'rail-phone', 'rail-tablet',
                                 'set-editor', 'aura-editor', 'mobs', 'bookmarks'):
                        preview = data / f'Documents/aqw-{name}.png'
                        (output / f'{name}.png').write_bytes(preview.read_bytes())
                    (output / 'map-readings.json').write_text(json.dumps(evidence, indent=2) + '\n')
                    print(json.dumps(evidence), flush=True)
                    return
                time.sleep(1)
                continue
            if any(s in text for s in ('Native margins: unavailable', 'Native margins unavailable:', 'clipping check failed')):
                raise RuntimeError('The native background extension did not initialize correctly.')
            if all(s in text for s in ('Native margins: active;', 'clipping=verified',
                                      'scale=showAll', 'Map regression passed:', 'External asset check passed:')):
                time.sleep(5)
                result = {'runtime': 'iOS Simulator', 'device': device['name'],
                          'native_extension_loaded': True, 'texture_resource_loaded': True,
                          'phone_and_tablet_gutters_painted': True, 'game_area_transparent': True,
                          'background_input_disabled': True, 'game_aspect_ratio_preserved': True,
                          'map_and_movement_coordinates_checked': True, 'physical_device_verified': False}
                (output / 'native-background.json').write_text(json.dumps(result, indent=2) + '\n')
                print(json.dumps(result), flush=True)
                return
            time.sleep(1)
        raise RuntimeError('The requested verification did not finish in iOS Simulator:\n' + text[-3000:])
    finally:
        if marker.exists(): (output / 'startup.log').write_bytes(marker.read_bytes())
        try:
            subprocess.run(['xcrun', 'simctl', 'io', udid, 'screenshot', output / 'native-background.png'],
                           check=False, timeout=30)
        except subprocess.TimeoutExpired:
            pass
        subprocess.run(['xcrun', 'simctl', 'terminate', udid, bundle_id], check=False, timeout=30)


if __name__ == '__main__':
    main()
