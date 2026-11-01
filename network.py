"""Discover physical LAN addresses without contacting an external service."""
import ipaddress
import re
import subprocess
import time

_cache = (0, [])


def ipad_urls(port=8765):
    global _cache
    now = time.monotonic()
    if now - _cache[0] > 10:
        addresses = []
        try:
            result = subprocess.run(['/sbin/ifconfig'], capture_output=True, text=True, timeout=2)
            for block in re.split(r'(?=^\w[^\n]*: flags=)', result.stdout, flags=re.M):
                if not re.match(r'en\d+:', block) or 'status: active' not in block:
                    continue
                for raw in re.findall(r'^\s+inet (\S+)', block, flags=re.M):
                    address = ipaddress.ip_address(raw)
                    if address.is_private and not address.is_loopback and not address.is_link_local:
                        addresses.append(str(address))
        except (OSError, ValueError, subprocess.TimeoutExpired):
            pass
        _cache = (now, list(dict.fromkeys(addresses)))
    return ['http://%s:%s' % (address, port) for address in _cache[1]]
