"""Render VoiceDrop's original demo, three soft, ascending glass notes."""
import array
from math import sin, cos, exp, pi
from pathlib import Path
import random
import subprocess
import tempfile
import wave

site = Path(__file__).resolve().parent.parent / 'docs' / 'assets'
rate = 24000
rng = random.Random(481)
samples = []
for i in range(rate * 4):
    t = i / rate
    s = 0.0
    for start, f in ((.18, 329.628), (1.05, 493.883), (1.94, 659.255)):
        x = t-start
        if x < 0:
            continue
        phase = 2*pi*f*x
        hit = (1-exp(-x*480))
        body = (.5*sin(phase)+.22*sin(phase*1.002))*exp(-2.44*x)
        overtone = .16*sin(2*phase)*exp(-3.3*x) + .13*sin(3.007*phase)*exp(-5*x)
        shimmer = .054*sin(phase*4.2)*exp(-7*x)+.045*rng.uniform(-1,1)*exp(-240*x)
        s += hit*(body+overtone+shimmer)
    samples.append(s*max(0,min(1, (4-t)*3)))
data = array.array("h", (int(v*26000) for v in samples))
with tempfile.TemporaryDirectory() as td:
    wav = Path(td) / "notes.wav"
    with wave.open(str(wav), "wb") as out:
        out.setparams((1,2,rate,len(samples),"NONE",""))
        out.writeframes(data.tobytes())
    subprocess.run(["afconvert",str(wav),str(site / "three-notes.m4a"),"-f","m4af","-d","aac@24000","-b","64000"],check=True)
    # A small amplitude envelope avoids decoding the sound before the visitor presses Play.
    peaks = [int(max(map(abs,data[i:i+600]))**.55/26000**.55*100) for i in range(0,len(data),600)]
    (site/'peaks.js').write_text('export const peaks = '+str(peaks)+';\n')
