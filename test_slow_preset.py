#!/usr/bin/env python3
"""Interactive direct CGI test. Only sends a speed-2 recall; never VISCA recall."""
import getpass
import json
from pathlib import Path
import urllib.error
import urllib.request

import camera_http
from server import validate_config

ROOT = Path(__file__).resolve().parent
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def disable_controller():
    base = 'http://127.0.0.1:8765'
    try:
        with OPENER.open(base + '/api/state', timeout=2) as response:
            state = json.load(response)
    except (OSError, ValueError):
        print('Could not reach PTZ Local. Turn Live control OFF manually before continuing.')
        if input('Is Live control OFF? Type yes to continue: ').strip().lower() != 'yes':
            raise ValueError('Test cancelled; no camera recall sent.')
        return
    request = urllib.request.Request(base + '/api/live',
        data=json.dumps({'enabled': False}).encode(),
        headers={'Content-Type': 'application/json', 'X-PTZ-Token': state['token']}, method='POST')
    with OPENER.open(request, timeout=3) as response:
        result = json.load(response)
    if result.get('live') is not False:
        raise ValueError('Could not disable Live control; no camera recall sent.')
    print('PTZ Local Live control is OFF.')


def main():
    config = validate_config(json.loads((ROOT / 'camera.json').read_text()))
    if config['mode'] != 'visca-udp':
        raise ValueError('Configure the Sony camera address in PTZ Local first.')
    host = config['host']
    print('DIRECT SONY PRESET SPEED TEST')
    print('Camera: ' + host)
    print('Speed: 2 / 24. Choose a preset different from the current position.')
    print('This will move the camera. It will not save or overwrite any preset.')
    layout = json.loads((ROOT / 'preset-layout.json').read_text()) if (ROOT / 'preset-layout.json').exists() else {'sunday': list(range(6)), 'sonlight': list(range(6, 12))}
    names = json.loads((ROOT / 'preset-names.json').read_text()) if (ROOT / 'preset-names.json').exists() else {}
    for profile, slots in layout.items():
        for index, memory in enumerate(slots):
            print('  Camera slot %d: %s preset %d%s' % (memory + 1, profile, index + 1, ' · ' + names[str(memory)] if names.get(str(memory)) else ''))
    slot = int(input('Camera preset slot to recall [1]: ').strip() or '1')
    if not 1 <= slot <= 16:
        raise ValueError('Choose a slot from 1 to 16.')
    disable_controller()
    print('Sending ONLY HTTP PresetCall=%d,2. There is no fast VISCA fallback.' % slot)
    try:
        camera_http.recall(host, slot - 1, 2, '', '')
    except OSError as error:
        if 'Camera login rejected' not in str(error):
            raise
        print('The camera requires a web login. Password is hidden and will not be saved.')
        username = input('Camera web username [admin]: ').strip() or 'admin'
        password = getpass.getpass('Camera web password: ')
        camera_http.recall(host, slot - 1, 2, username, password)
    print('\nHTTP request accepted. This does not confirm physical camera arrival.')
    print('Please report: did it reach the right preset, and was pan/tilt noticeably slower?')
    print('Live control remains OFF. Run this test again for another preset if needed.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        print('\nTEST FAILED: ' + str(error))
        print('No fast fallback was sent. Please share this error message (not the password).')
    except (KeyboardInterrupt, EOFError):
        print('\nTest cancelled.')
    finally:
        try:
            input('\nPress Return to close.')
        except (KeyboardInterrupt, EOFError):
            pass
