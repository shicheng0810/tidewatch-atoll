"""Render the original Tidewatch score. Needs numpy and soundfile, not at run time.
All samples are synthesized here. A4 = 432 Hz. No microphone or sample packs.
"""
from pathlib import Path
import soundfile
import numpy as np

ROOT = Path(__file__).resolve().parents[1] / "game" / "audio"
RATE = 32000
rng = np.random.default_rng(818)
tau = 2 * np.pi
ROOT.mkdir(exist_ok=True)


def wave(midi):
    return 432 * 2 ** ((midi - 69) / 12)


def render(name, data, peak=.65):
    data = np.asarray(data, dtype=np.float32)
    data = data / max(.0001, np.abs(data).max()) * peak
    data = np.clip(data, -.99, .99).astype("<f4")
    soundfile.write(str(ROOT / (name+".ogg")),data,RATE,format="OGG",subtype="VORBIS")


def hit(buffer, offset, duration, note, inst, gain, pan=0):
    length = max(4, round(duration * RATE))
    t = np.arange(length) / RATE
    f = wave(note)
    p = tau * f * t
    vol = np.minimum(1, t * 260) * np.minimum(1, (duration - t) * 14)
    if inst == "marimba":
        sig = np.sin(p) + .48 * np.sin(3.98 * p) * np.exp(-26*t) + .16 * np.sin(8.15*p)*np.exp(-45*t)
        sig *= np.exp(-5.2*t)
    elif inst == "pluck":
        sig = sum((np.sin(p * h) + np.sin(p * h * 1.002)) * np.exp(-t*(3+2*h)) / (h**1.34)
                  for h in range(1, 6)) * .54
    elif inst == "pad":
        sig = np.sin(p+.08*np.sin(4*t))*.64 + .32*np.sin(p*1.005) + .16*np.sin(2*p)
        vol *= np.minimum(1, t * 2.5)*np.minimum(1, (duration-t)*2)
    elif inst == "pipe":
        u = p+.34*np.sin(29*t)*np.minimum(1,t*4)
        sig = np.sin(u)+.115*np.sin(2*u)+.055*np.sin(u*3)
        sig *= np.minimum(1,t*22)*np.minimum(1,(duration-t)*8)*np.exp(-.85*t)
    elif inst == "bass":
        sig = (np.sin(p)+.38*np.sin(2*p)+.15*np.sin(3*p)) * np.exp(-2.45*t)
    elif inst == "kick":
        sig = np.sin(tau*(50*t-5*np.exp(-t*40)))*np.exp(-16*t)
    elif inst == "wood":
        sig = (np.sin(p)+.46*np.sin(1.52*p)+.33*np.sin(2.3*p))*np.exp(-54*t)
    elif inst == "hat":
        sig = np.diff(rng.normal(0,.49,length+1))*np.exp(-24*t)
    elif inst == "bell":
        sig = (np.sin(p)+.26*np.sin(p*2.01)+.12*np.sin(p*3.2))*np.exp(-3.8*t)
    else:
        raise ValueError(inst)
    index = (int(offset*RATE) + np.arange(length)) % len(buffer)
    sig = sig * vol * gain
    if buffer.ndim == 1:
        buffer[index] += sig
    else:
        buffer[index, 0] += sig * np.sqrt((1-pan)*.5)
        buffer[index, 1] += sig * np.sqrt((1+pan)*.5)


def score(storm=False):
    beat = .5 if storm else .625
    bars = 24
    audio = np.zeros((int(bars*4*beat*RATE), 2))
    parts = [
        (38,[54,57,62,64]), (33,[52,57,61,64]), (35,[54,57,62,66]), (31,[50,55,59,62]),
        (38,[54,57,62,66]), (40,[55,59,62,64]), (31,[55,59,62,66]), (33,[52,57,59,64]),
        (35,[50,54,59,62]), (30,[49,54,57,61]), (31,[50,55,59,62]), (38,[54,57,62,64]),
        (28,[47,52,55,59]), (35,[50,54,59,62]), (31,[50,55,59,62]), (33,[52,57,61,64])]
    melody = [
        [(-.5,69,.37),(0,74,.85),(1,76,.5),(1.75,78,.68),(3,81,1.25)],
        [(.75,76,.48),(1.5,73,.77),(2.5,69,.55)],
        [(0,71,.82),(1,74,.51),(1.75,78,.84),(2.75,76,.28),(3.25,74,.9)],
        [(1,71,.87),(2.5,67,1.22)],[(0,69,.68),(.75,74,.56),(1.5,78,1.63)],
        [(0,76,.44),(.75,74,.67),(1.5,71,.74),(2.5,67,1.21)],
        [(.5,71,.72),(1.5,74,.65),(2.25,78,.57),(3,79,.83)],
        [(.25,76,.88),(1.5,73,.65),(2.5,69,1.15)]]
    order = list(range(8)) + list(range(8,16)) + [0,1,2,3,5,7,6,0]
    for bar in range(bars):
        root, chord = parts[((bar%8)+8) if storm else order[bar]]
        at = bar*4*beat
        def add(pos, dur, note, inst, vol, pan=0):
            hit(audio, at+pos*beat, dur*beat, note, inst, vol, pan)
        for j, nn in enumerate(chord):
            add(j*.019,4.4,nn,"pad",.076,(j-1.5)*.38)
            for off in ([.5,1.75,2.5,3.25] if storm else [.68,2.49]):
                add(off+j*.026,1.1,nn+12,"pluck",.116,-.34)
        for tick in range(8 if storm else 4):
            add(tick*(.5 if storm else 1.),.7,chord[(tick+bar)%4]+12,"marimba",.086,.51)
        for off, n in [(0,root),(1.55,root+7),(2.52,root+12),(3.5,root+7)]:
            add(off,1.4,n,"bass",.326)
        if storm:
            for off in [0,.75,1.5,2.,2.75,3.5]:
                add(off,.69,41,"kick",.41 if off in [0,2] else .19)
            if bar%2==0:
                add(0,2.8,chord[1],"pipe",.208,.17)
                add(2.52,1.3,chord[2],"pipe",.154,-.2)
        elif bar<8:
            for off,n,d in melody[bar]:
                add(off,d+.25,n,"marimba",.373,.13)
        elif bar<16:
            if bar%2==0:
                add(.5,1.5,chord[2]+12,"pipe",.167,.08)
                add(2.3,1.65,chord[3]+12,"pipe",.146,.08)
        elif bar<22:
            for off,n,d in melody[order[bar]]:
                add(off,d,n,"pipe",.185,.15)
        else:
            for j,n in enumerate(chord):
                add(j*.51,1.3,n+12,"bell",.153,-.13)
        if bar>=4 or storm:
            for off in [0,1,2,3]:
                add(off+.5,.44,70,"hat",.084,.68)
                if off%2:
                    add(off,.46,68,"wood",.111,-.58)
    dry=audio.copy()
    for delay, amt in [(beat*.5,.107),(beat*.75,.102),(beat*1.5,.059)]:
        audio+=np.roll(dry[:,::-1],int(RATE*delay),axis=0)*amt
    render("fog_front" if storm else "sailing_home",audio,.49)


def stinger(name, notes, kind, step, peak=.72):
    data=np.zeros(round((step*len(notes)+.9)*RATE))
    for j, n in enumerate(notes):
        hit(data,.001+j*step,.72,n,kind,.91)
    render(name,data,peak)


score()
score(True)
for args in [
    ("tick",[75],"wood",.04,.4),("pick",[69,76],"marimba",.061),("pip",[74],"marimba",.083),
    ("coin",[81,88],"bell",.088),("right",[69,74,78,81],"marimba",.098),
    ("oops",[62,57,54],"pluck",.119),("depart",[62,69,74],"pipe",.101),
    ("open",[76,81,85],"bell",.085),("home",[62,66,69,74,78,81,86],"bell",.127),
    ("flag",[76,74],"wood",.062),("gloss",[50,52,50],"wood",.077),
    ("pixel",[81,86],"marimba",.041),("marrow",[62,66,69],"pluck",.054)
]:
    stinger(*args)

for name,duration in [("surf",16),("rain",13),("splash",.68),("thunder",2.4)]:
    n=round(RATE*duration)
    t=np.arange(n)/RATE
    stereo=[]
    for channel in range(2):
        white=rng.normal(size=n)
        f=np.fft.rfftfreq(n,1/RATE)
        cutoff={"surf":970,"rain":3600,"splash":1400,"thunder":122}[name]
        gain=(1-np.exp(-f/(cutoff*.22)))/(1+(f/cutoff)**2)
        data=np.fft.irfft(np.fft.rfft(white)*gain,n)
        if name=="surf":
            data*=.48+.28*np.sin(tau*t/4+.39*channel)+.16*np.sin(tau*3*t/duration)
        if name=="rain":
            data*=.79+.13*np.sin(tau*t/duration)
        if name in ["splash","thunder"]:
            data*=np.minimum(1,t*50)*np.exp(-t*4/duration)*np.minimum(1,(duration-t)*35)
        stereo.append(data)
    render(name,np.stack(stereo,axis=1))
