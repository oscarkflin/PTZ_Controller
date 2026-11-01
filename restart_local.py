#!/usr/bin/env python3
"""User-launched restart, including services started by a relative .command path."""
import json
import os
from pathlib import Path
import signal
import subprocess
import time
import urllib.request

import launch


def listener_pid():
    result = subprocess.run(['/usr/sbin/lsof', '-nP', '-t', '-iTCP:8765', '-sTCP:LISTEN'], capture_output=True, text=True)
    pids = set(result.stdout.split())
    if not pids:
        return None
    if len(pids) != 1 or not next(iter(pids)).isdigit():
        raise RuntimeError('Could not identify one PTZ Local listener; no process was stopped.')
    pid = int(next(iter(pids)))
    cwd = subprocess.run(['/usr/sbin/lsof', '-a', '-p', str(pid), '-d', 'cwd', '-Fn'], capture_output=True, text=True)
    if 'n' + str(launch.ROOT) not in cwd.stdout.splitlines():
        raise RuntimeError('Port 8765 belongs to a process outside PTZ Local; no process was stopped.')
    return pid


def main():
    pid = listener_pid()
    if pid:
        print('Stopping the old PTZ Local server (PID %s)…' % pid, flush=True)
        # Stop camera motion through the old server before stopping the service.
        with launch.OPENER.open(launch.URL + '/api/state', timeout=2) as response:
            state = json.load(response)
        request = urllib.request.Request(launch.URL + '/api/live', data=b'{"enabled":false}',
            headers={'Content-Type':'application/json', 'X-PTZ-Token':state['token']}, method='POST')
        with launch.OPENER.open(request, timeout=3) as response:
            if json.load(response).get('live') is not False:
                raise RuntimeError('Could not turn Live OFF; restart cancelled.')
        os.kill(pid, signal.SIGINT)
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            if listener_pid() is None:
                break
            time.sleep(.2)
        else:
            raise RuntimeError('Old server did not exit. No second server was started.')
    launch.STATE.mkdir(parents=True, exist_ok=True)
    (launch.STATE / 'server.pid').unlink(missing_ok=True)
    print('Starting the updated controller. Live control starts OFF.', flush=True)
    launch.main()
    with launch.OPENER.open(launch.URL + '/api/state', timeout=2) as response:
        state = json.load(response)
    if state.get('preset_recall_transport') != 'http-speed':
        raise RuntimeError('The server started without slow HTTP preset support.')
    print('Verified: website uses slow HTTP preset recall, default speed %s.' % state['preset_speed'], flush=True)
    print('Refresh Safari and turn Live control ON.', flush=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('RESTART FAILED: ' + str(error), flush=True)
    finally:
        try:
            input('Press Return to close.')
        except (EOFError, KeyboardInterrupt):
            pass
