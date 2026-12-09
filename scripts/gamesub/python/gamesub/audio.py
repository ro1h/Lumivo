"""Explicit recording inputs and Windows speaker loopback for live matching.

Keep audio drivers lazy: Lumivo's PCM worker does not open local audio devices.
Numeric IDs belong to sounddevice; loopback:N belongs to PyAudioWPatch.
"""
import sys
from types import SimpleNamespace
import warnings

import numpy as np


def device_id(value):
    if isinstance(value, str) and value.startswith('loopback:'):
        index = value.removeprefix('loopback:')
        if index.isascii() and index.isdecimal():
            return f'loopback:{int(index)}'
        raise ValueError('Speaker loopback device must be loopback:N')
    try:
        return int(value)
    except (TypeError, ValueError):
        raise ValueError('Choose a recording device number or loopback:N') from None


def _loopback_driver():
    if sys.platform != 'win32':
        raise RuntimeError('Speaker loopback capture requires Windows; on other platforms choose a virtual sound card recording endpoint')
    try:
        import pyaudiowpatch
    except ImportError as exc:
        raise RuntimeError('Speaker loopback capture requires PyAudioWPatch; install the Windows dependencies in requirements.txt') from exc
    return pyaudiowpatch


def devices():
    import sounddevice as sd

    hosts = sd.query_hostapis()
    result = [(i, d['name'], hosts[d['hostapi']]['name'],
               int(d['default_samplerate']), int(d['max_input_channels']))
              for i, d in enumerate(sd.query_devices()) if d['max_input_channels'] > 0]
    if sys.platform == 'win32':
        try:
            pa = _loopback_driver()
        except RuntimeError as exc:
            warnings.warn(str(exc), RuntimeWarning, stacklevel=2)
        else:
            with pa.PyAudio() as manager:
                # Host API label for loopback devices (escaped Chinese, kept as-is).
                result.extend((f"loopback:{int(d['index'])}", d['name'], 'Windows WASAPI \u56de\u73af',
                               int(d['defaultSampleRate']), int(d['maxInputChannels']))
                              for d in manager.get_loopback_device_info_generator()
                              if d['maxInputChannels'] > 0)
    return result


class AudioInput:
    """Own one selected input; expose float32 frames and the PortAudio ADC clock."""
    def __init__(self, device):
        self.device = device_id(device) if device is not None else None
        self.loopback = isinstance(self.device, str)
        self.manager = self.stream = None
        self.error = None

    def __enter__(self):
        try:
            if self.loopback:
                self.pa = _loopback_driver()
                self.manager = self.pa.PyAudio()
                info = self.manager.get_device_info_by_index(int(self.device.split(':')[1]))
                if not info.get('isLoopbackDevice') or info['maxInputChannels'] <= 0:
                    raise ValueError('The selected device is not a speaker loopback endpoint; refresh the device list and choose again')
                self.rate = int(info['defaultSampleRate'])
                # Shared loopback must use the render endpoint's full mix layout.
                self.channels = int(info['maxInputChannels'])
            else:
                import sounddevice as sd
                self.sd = sd
                info = sd.query_devices(self.device, 'input')
                self.rate = int(info['default_samplerate'])
                self.channels = min(2, int(info['max_input_channels']))
            return self
        except BaseException:
            self.__exit__(None, None, None)
            raise

    def start(self, callback):
        if self.loopback:
            def receive(data, frames, clock, status):
                try:
                    samples = np.frombuffer(data, dtype='float32').reshape(frames, self.channels)
                    timing = SimpleNamespace(inputBufferAdcTime=clock['input_buffer_adc_time'],
                                             currentTime=clock['current_time'])
                    callback(samples, frames, timing, status)
                    return None, self.pa.paContinue
                except Exception as exc:
                    self.error = exc
                    return None, self.pa.paAbort
            self.stream = self.manager.open(input=True, input_device_index=int(self.device.split(':')[1]),
                format=self.pa.paFloat32, rate=self.rate, channels=self.channels,
                frames_per_buffer=0, stream_callback=receive, start=False)
            self.stream.start_stream()
        else:
            self.stream = self.sd.InputStream(device=self.device, samplerate=self.rate,
                channels=self.channels, dtype='float32', callback=callback, blocksize=0)
            self.stream.start()

    @property
    def active(self):
        if self.error is not None:
            raise RuntimeError(f'Speaker loopback capture failed: {self.error}') from self.error
        return self.stream.is_active() if self.loopback else self.stream.active

    def __exit__(self, *args):
        try:
            if self.stream is not None:
                self.stream.close()
        finally:
            if self.manager is not None:
                self.manager.terminate()
