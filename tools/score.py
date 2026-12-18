"""Original procedural audio. Run with Python 3 from the project root."""
from array import array
from math import sin, exp, tau, tanh
from pathlib import Path
from random import Random
import wave

out = Path("assets/audio")
rate = 24000
rng = Random(77)


def save(name, channels, peak):
    gain = peak / max(max(abs(min(c)), abs(max(c))) for c in channels)
    with wave.open(str(out / (name + ".wav")), "wb") as w:
        w.setparams((len(channels), 2, rate, 0, "NONE", ""))
        w.writeframes(array("h", (round(v*gain*32767) for p in zip(*channels) for v in p)).tobytes())


def effects():
    for index in range(3):
        samples = []
        modes = [(hz*rng.uniform(.92,1.08)*tau, amp, decay) for hz,amp,decay in
                 [(162,.62,12),(319,.42,8),(581,.36,6),(895,.23,5),(1561,.21,9),(2784,.15,13),(4970,.09,29)]]
        last = 0
        for i in range(rate):
            t = i/rate
            noise = rng.uniform(-1,1)
            ring = sum(sin(hz*t)*amp*exp(-decay*t) for hz,amp,decay in modes)
            snap = (noise-last)*(.9*exp(-130*t)+.24*exp(-195*abs(t-.026)))
            last = noise
            samples.append(tanh(1.5*(ring+snap))*min(1,i/14,(rate-i)/500))
        save("steel_"+str(index),[samples],.83)
    rumble = []
    low = high = 0
    for i in range(rate*2):
        t = i/rate
        high += .12*(rng.uniform(-1,1)-high)
        low += .022*(high-low)
        bass = sin(tau*(43*t-2.5*exp(-32*t))) * exp(-7*t)
        rumble.append(tanh(7*low+1.2*high+bass)*min(1,t*90)*exp(-2.9*t))
    save("impact_low",[rumble],.85)


def menu():
    # 80 BPM, sixteen bars. Overlaps and delay tails wrap across the loop seam.
    beat = .75
    n = int(64*beat*rate)
    left, right = (array("f",[0])*n for _ in range(2))
    def note(start, midi, length, amp, pan, attack, decay, pad=False):
        omega = tau*440*2**((midi-69)/12)
        phase = rng.random()*tau
        first = round(start*beat*rate)
        for j in range(int(rate*length)):
            t = j/rate
            env = min(1,t/attack,(length-t)/(.75 if pad else .27))
            a = omega*t
            if pad:
                tone = sin(a+phase)+.55*sin(a*1.002)+.19*sin(a*2.001+phase)+.12*sin(a*3)
            else:
                tone = sin(a)+exp(-3*t)*(.46*sin(a*2.002)+.23*sin(a*3.006)+.1*sin(a*5.01))
            sample = env*env*(3-2*env)*amp*exp(-decay*t)*tone
            k = (first+j)%n
            left[k] += sample*(1-pan)
            right[k] += sample*(1+pan)
    chords = [(38,45,53,60,64),(34,41,50,57,60),(41,48,53,57,64),(36,43,52,55,62),
              (38,45,53,60,65),(34,41,50,53,57),(31,43,50,58,62),(33,45,52,55,61)]
    melody = [69,65,64,67,69,72,70,64,76,72,69,67,65,64,62,61]
    for bar in range(16):
        chord = chords[bar%8]
        start = bar*4
        for j,m in enumerate(chord):
            note(start-.42,m,4.03,.19 if not j else .075,(-1)**j*j*.12,.95,.11,True)
        note(start,melody[bar],3.1,.26,.13,.014,1.4)
        note(start+2.5,chord[3]+12,2.1,.126,-.27,.018,1.8)
        if 3<=bar<15:
            for k in range(8):
                note(start+.5*k,chord[[0,2,1,3,2,4,1,2][k]],1.4,.117 if k%4==0 else .065,(-1)**k*.29,.025,3.9)
        if 8<=bar<14:
            note(start+.95,melody[bar]-12,3.8,.102,-.31,.86,.22,True)
    for ch,delay in [(left,.321),(right,.423)]:
        source = ch[:]
        for i in range(n):
            ch[i] += .19*source[i-int(delay*rate)]+.09*source[i-int(delay*2.05*rate)]
    save("district_dusk",[left,right],.8)


if __name__ == "__main__":
    effects()
    menu()
