"""Synthesize the family's two-tap question and the three-tap reply."""
from array import array
from math import sin, exp, pi
import wave


def write_knocks(folder):
    hz = 32000
    # A brief hammer strike followed by the ringing non-harmonic partials
    # of a pipe. The reply is duller and comes from farther away.
    for filename, pattern in [('ask', (0, 0.23)), ('answer', (0, 0.23, 1.05, 1.38, 1.82))]:
        buffer = [0.] * int(hz * (pattern[-1] + 1.1))
        for j, start in enumerate(pattern):
            distant = j >= 2
            f = (460 if distant else 605) + (j % 2) * 6
            offset = int(hz * start)
            for i in range(hz):
                t = i / hz
                phase = 2 * pi * f * t
                tone = sin(phase) * exp(-t * (6 if distant else 11))
                tone += sin(phase * 2.71) * 0.7 * exp(-t * 18)
                tone += sin(phase * 0.41) * 1.3 * exp(-t * 53)
                signal = min(1, t * 1500) * (0.64 if distant else 0.93) * tone
                buffer[offset + i] += signal
                buffer[offset + i + int(0.083 * hz)] += signal * (0.24 if distant else 0.10)
        peak = max(abs(n) for n in buffer)
        with wave.open(str(folder / (filename + '.wav')), 'wb') as out:
            out.setparams((1, 2, hz, 0, 'NONE', 'not compressed'))
            out.writeframes(array('h', (round(n * 29600 / peak) for n in buffer)).tobytes())
