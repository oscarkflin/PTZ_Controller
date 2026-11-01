import threading
import unittest
import urllib.error
from unittest.mock import MagicMock, patch

import camera_http
from server import Controller, command


class PresetSpeedTests(unittest.TestCase):
    def controller(self):
        c = Controller()
        c.config = dict(mode='visca-udp', host='192.168.4.37', port=52381, framing='sony')
        c.live = True
        c.configure_preset_speed(dict(enabled=True, speed=5, username='operator', password='test-only'))
        return c

    def test_custom_recall_mapping_and_no_fast_fallback(self):
        c = self.controller()
        with patch.object(c, 'send') as send, patch('camera_http.recall') as recall:
            c.execute(dict(action='recall', profile='sonlight', preset=0))
            recall.assert_called_once_with('192.168.4.37', 6, 5, 'operator', 'test-only')
            self.assertEqual(send.call_count, 2)  # Only pre-motion stops, never fast recall.
            self.assertNotIn(command(dict(action='recall',profile='sonlight',preset=0)), [call.args[0] for call in send.call_args_list])
        with patch.object(c, 'send') as send, patch('camera_http.recall', side_effect=OSError('login rejected')):
            with self.assertRaisesRegex(OSError, 'login rejected'):
                c.execute(dict(action='recall', preset=0))
            self.assertEqual(send.call_count, 2)

    def test_stop_does_not_wait_for_http_and_stops_again_after_delayed_recall(self):
        c = self.controller()
        started, finish = threading.Event(), threading.Event()
        def request(*args):
            started.set()
            self.assertTrue(finish.wait(1))
        with patch.object(c,'send') as send, patch('camera_http.recall',side_effect=request):
            worker=threading.Thread(target=lambda: c.execute(dict(action='recall',preset=0)))
            worker.start()
            self.assertTrue(started.wait(1))
            c.execute(dict(action='stop'))
            self.assertEqual(send.call_count,4)
            finish.set(); worker.join(1)
            self.assertFalse(worker.is_alive())
            self.assertEqual(send.call_count,6)

    def test_default_save_and_live_gating(self):
        c=self.controller()
        with patch.object(c,'send') as send, patch('camera_http.recall') as recall:
            c.execute(dict(action='save',preset=0))
            recall.assert_not_called()
            send.assert_called_once_with(command(dict(action='save',preset=0)))
            c.live=False; c.execute(dict(action='recall',preset=0)); recall.assert_not_called()
            c.live=True
            c.configure_preset_speed(dict(enabled=False,speed=5))
            self.assertIsNone(c.camera_login)
            send.reset_mock(); c.execute(dict(action='recall',preset=0))
            recall.assert_called_once_with('192.168.4.37',0,2,'','')

    def test_default_is_http_speed_two_without_login_or_apply(self):
        c=Controller()
        c.config=dict(mode='visca-udp',host='192.168.4.37',port=52381,framing='sony')
        c.live=True
        self.assertEqual(c.preset_speed,2)
        with patch.object(c,'send') as send, patch('camera_http.recall') as recall:
            c.execute(dict(action='recall',preset=0))
            recall.assert_called_once_with('192.168.4.37',0,2,'','')
            self.assertEqual(send.call_count,2)

    def test_validation_and_camera_binding(self):
        c=self.controller()
        for invalid in (0,25,True,1.5):
            with self.assertRaises(ValueError):
                c.configure_preset_speed(dict(enabled=True,speed=invalid,username='operator',password='x'))
        c.config['host']='192.168.4.38'
        with patch.object(c,'send'), patch('camera_http.recall') as recall:
            c.execute(dict(action='recall',preset=0))
            recall.assert_called_once_with('192.168.4.38',0,5,'','')

    def test_http_cgi_numbering_referrer_timeout_and_authentication_failure(self):
        opener=MagicMock()
        opener.open.return_value.__enter__.return_value.status=204
        with patch('camera_http.urllib.request.build_opener',return_value=opener):
            camera_http.recall('192.168.4.37',6,5,'operator','test-only')
            request=opener.open.call_args.args[0]
            self.assertEqual(request.full_url,'http://192.168.4.37/command/presetposition.cgi?PresetCall=7,5')
            self.assertEqual(request.get_header('Referer'),'http://192.168.4.37/')
            self.assertEqual(opener.open.call_args.kwargs['timeout'],2)
            opener.open.side_effect=urllib.error.HTTPError(request.full_url,401,'Unauthorized',{},None)
            with self.assertRaisesRegex(OSError,'Camera login rejected'):
                camera_http.recall('192.168.4.37',0,5,'operator','test-only')
