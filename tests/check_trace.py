"""Validate one 30 fps audio file per trace. Python 3, standard library only."""
import argparse
from pathlib import Path

def check(path, expect_end, expect_switch):
    rate = 0
    ticks = switches = ends = seeks = starts = closes = 0
    max_lag = 0
    epoch = 0
    last_played = 0
    previous = 0
    lines = path.read_text(encoding='utf-8-sig', errors='replace').splitlines()
    # A paused seek presents immediately. The first tick in the new
    # epoch can therefore precede the seek event by one frame.
    seek_epochs = {int(dict(t.split('=',1) for t in line.split())['epoch'])
                   for line in lines if line.startswith('event=seek ')}
    for line_no, line in enumerate(lines, 1):
        def require(ok, message):
            if not ok:
                raise SystemExit(f'FAIL {path}:{line_no} {message}')
        if line.startswith('audio=PCM '):
            rate = int(dict(kv.split('=', 1) for kv in line.split())['hz'])
        if not line.startswith('event='):
            continue
        row = dict(kv.split('=', 1) for kv in line.split())
        event = row['event']
        active = row['audio_master'] == 'true'
        n = {k:int(v) for k,v in row.items() if v.isdigit()}
        require(rate > 0 and n['epoch'] > 0, 'no PCM voice')
        require(n['underruns'] == 0, 'audio starvation')
        require(0 <= n['played'] <= n['submitted_out'], 'output count')
        require(0 <= n['input_used'] <= n['rendered_in'] <= n['pcm_in'], 'source count')
        require(n.get('peak_lag_ms', 0) <= 250, 'presented video exceeds 250 ms behind media')
        if active or event == 'end':
            pct = n.get('rate_pct', n.get('speed', 1) * 100)
            require(abs(n['submitted_out']*pct - n['rendered_in']*100) < max(100, pct), 'ratio')
            require(n['input_used'] == min(n['played']*pct//100,n['rendered_in']), 'played frames')
            pos = n['base_ms'] + n['input_used']*1000//rate
            require(0 <= n['audio_ms']-pos <= 1, 'clock conversion')
        is_seek = n['epoch'] != epoch and n['epoch'] in seek_epochs
        if n['epoch'] != epoch:
            require(n['epoch'] == epoch+1 and n['played'] == 0, 'voice reset')
            require(n['media_ms'] == n['base_ms'], 'clock origin')
            epoch = n['epoch']
            last_played = 0
        require(n['played'] >= last_played, 'played counter reversed')
        last_played = n['played']
        if not is_seek:
            require(n['media_ms'] >= previous, 'media time reversed')
        previous = n['media_ms']
        if event == 'start':
            starts += 1
            require(active, 'no audio master on start')
        if event == 'tick' and active:
            ticks += 1
            require(n['media_ms'] == n['comment_ms'], 'comment clock')
            if n.get('cues') and 'sample_age_us' in n:
                hz = n['comment_fps']
                require(hz in (0, 30, 60, 120), 'invalid comment rate')
                period_us = (1000000 + hz - 1) // hz if hz else 0
                require(n['sample_age_us'] <= period_us, 'overlay missed a sampling deadline')
                # XAudio2 reports samples in mixer quanta. One interval of
                # position reuse plus 25 ms tolerance covers both clocks.
                lag = n['media_ms'] - n['sample_ms']
                allowed = 0 if not hz else (period_us + 25000)*pct//100000 + 1
                require(0 <= lag <= allowed, 'visible overlay is stale')
            end = n.get('length_ms', 0)
            expected = min(n['audio_ms'], end) if end else n['audio_ms']
            require(n['media_ms'] == expected, 'audio clock (use aligned test tracks)')
            max_lag = max(max_lag,abs(n['media_ms']-n['video_ms']))
            require(max_lag <= 250, 'video clock outside 250 ms tolerance')
        if event in ('speed','seek'):
            require(active and n['played'] == 0 and n['queued'] > 0, 'new voice not primed')
            if event == 'speed':
                switches += 1
            else:
                seeks += 1
        if event == 'end':
            ends += 1
            require(n['pcm_in'] == n['input_used'] and n['submitted_out'] == n['played']
                    and n['queued'] == 0, 'incomplete drain')
            if ends == 1 and switches == 0 and seeks == 0:
                ratio = n['media_ms']/n['elapsed_ms']
                require(abs(ratio / (pct / 100) - 1) <= 0.03, 'end-to-end speed')
                print(f'{path.name} first end: {ratio:.4f}x, {n["pcm_in"]} in, {n["played"]} out')
        if event == 'close':
            closes += 1
    if starts != 1 or closes != 1 or not ticks or (expect_end and not ends) or (expect_switch and not switches):
        raise SystemExit(f'FAIL {path}: missing events or more than one file')
    print(f'PASS {path.name}: ticks={ticks}, max video difference at ticks={max_lag} ms, '
          f'switches={switches}, seeks={seeks}, ends={ends}')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--end',action='store_true',help='Require a complete run to EOS')
    parser.add_argument('--switch',action='store_true',help='Require a speed change')
    parser.add_argument('logs',nargs='+',type=Path)
    args = parser.parse_args()
    for log in args.logs:
        check(log, args.end, args.switch)
