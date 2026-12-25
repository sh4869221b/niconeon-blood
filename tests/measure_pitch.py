"""Offline regression for the repeated Front Left speaker-test recording.
Python 3 + NumPy. Only reads existing WAV loopback captures. Not used by the app.
"""
import argparse
import sys
import wave
from pathlib import Path
import numpy as np

def measure(path):
    with wave.open(str(path), 'rb') as w:
        if w.getframerate() != 48000 or w.getsampwidth() != 2 or w.getnchannels() != 1:
            raise ValueError('Expected 48 kHz mono signed 16-bit PCM WAV')
        x = np.frombuffer(w.readframes(w.getnframes()), '<i2').astype(np.float64) / 32768
    if np.max(np.abs(x)) < 0.005:
        raise ValueError('No usable output signal')
    # Estimate word repetition interval from 5 ms RMS bins, independent of pitch.
    env = np.sqrt(np.mean(x[:len(x)//240*240].reshape(-1,240)**2,axis=1))
    active = np.flatnonzero(env > 0.005)
    env = env[active[0]:active[-1]+1]
    if len(env) < 800:
        raise ValueError('Record at least four seconds of active audio')
    env -= np.mean(env)
    ac = np.correlate(env,env,'full')[len(env)-1:]
    # 0.5× can expand a 1.48 s repetition to 2.96 s. Search the
    # full playable range without using the expected speed as input.
    period = np.argmax(ac[100:min(650, len(env)//2)]) + 100
    # 40 ms windows every 10 ms, box average to 12 kHz. Find the earliest
    # strong normalized autocorrelation peak between 90 and 550 Hz.
    y = x[:len(x)//4*4].reshape(-1,4).mean(axis=1)
    pitch = []
    power = np.zeros(4097)
    for start in range(0,len(y)-480,120):
        v = y[start:start+480]
        v = v-v.mean()
        if np.mean(v**2) < 0.015**2:
            continue
        power += np.abs(np.fft.rfft(v*np.hanning(len(v)),8192))**2
        r = np.correlate(v,v,'full')[479:615]
        acc = np.r_[0,np.cumsum(v*v)]
        lag = np.arange(len(r))
        r = r/np.sqrt(np.maximum(acc[480-lag]*(acc[-1]-acc[lag]),1e-20))
        peaks = np.flatnonzero((r[1:-1]>r[:-2]) & (r[1:-1]>=r[2:]))+1
        peaks = peaks[(peaks>=22) & (peaks<=133)]
        if len(peaks) == 0 or r[peaks].max() < .65:
            continue
        k = peaks[r[peaks] >= .90*r[peaks].max()][0]
        offset = (r[k-1]-r[k+1])/(2*(r[k-1]-2*r[k]+r[k+1]))
        pitch.append(12000/(k+offset))
    if len(pitch) < 50:
        raise ValueError('Not enough voiced windows')
    f0 = np.median(pitch)
    freqs = np.fft.rfftfreq(8192,1/12000)
    peak = freqs[np.argmax(power*((freqs>=90)&(freqs<=550)))]
    print(f'{Path(path).name}: voiced={len(pitch)}, median_F0={f0:.2f} Hz, '
          f'spectral_peak={peak:.2f} Hz, repeat={period*5} ms, '
          f'envelope_corr={ac[period]/ac[0]:.3f}')
    return f0, peak, period, ac[period]/ac[0]

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('normal', type=Path, help='1.00x loopback WAV')
    parser.add_argument('changed', type=Path, help='Time-stretched loopback WAV')
    parser.add_argument('--speed', type=float, default=2.0, help='Expected rate, 0.50 to 2.00')
    args = parser.parse_args()
    if not 0.5 <= args.speed <= 2:
        parser.error('Expected speed outside player range')
    one, two = measure(args.normal), measure(args.changed)
    ratio = two[0]/one[0]
    speed = one[2]/two[2]
    print(f'F0 ratio={ratio:.4f}, tempo ratio={speed:.4f}')
    if not (0.97 <= ratio <= 1.03 and 0.97 <= speed/args.speed <= 1.03 and
            0.95 <= two[1]/one[1] <= 1.05 and min(one[3],two[3]) > 0.5):
        sys.exit('FAIL: pitch, tempo, spectral peak or repetition confidence')
    print('PASS')
