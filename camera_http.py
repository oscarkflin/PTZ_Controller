"""Sony SRG-300SE CGI preset recall; no automatic fallback to fast VISCA recall."""
import urllib.error
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def recall(host, memory, speed, username, password):
    base = 'http://%s' % host
    manager = urllib.request.HTTPPasswordMgrWithDefaultRealm()
    manager.add_password(None, base, username, password)
    opener = urllib.request.build_opener(
        urllib.request.ProxyHandler({}), NoRedirect(),
        urllib.request.HTTPDigestAuthHandler(manager),
        urllib.request.HTTPBasicAuthHandler(manager))
    # CGI numbers presets from 1; VISCA memory indices start at 0.
    request = urllib.request.Request(
        base + '/command/presetposition.cgi?PresetCall=%d,%d' % (memory + 1, speed),
        headers={'Referer': base + '/', 'Cache-Control': 'no-cache'})
    try:
        with opener.open(request, timeout=2) as response:
            if response.status not in (200, 204):
                raise OSError('Camera did not accept the preset recall')
    except urllib.error.HTTPError as error:
        if error.code == 401:
            raise OSError('Camera login rejected. Check the camera web username and password.') from None
        if error.code == 403:
            raise OSError('Camera denied preset control. Check web-user control permissions and Referer settings.') from None
        raise OSError('Camera returned HTTP %s. Slow preset recall was not confirmed; no fast recall was sent.' % error.code) from None
    except (urllib.error.URLError, TimeoutError) as error:
        raise OSError('Camera HTTP request failed or timed out. Recall delivery is uncertain; no fast fallback was sent.') from None
