"""Original synthesized effects. No samples or recordings from third parties."""
from pathlib import Path
import numpy as np
from scipy.signal import butter,sosfilt
from scipy.io.wavfile import write
out=Path(__file__).resolve().parents[1]/'GodotGame/assets/audio';out.mkdir(exist_ok=True)
sr=44100;rng=np.random.default_rng(27091982)
def lowpass(x,hz):return sosfilt(butter(3,hz,fs=sr,output='sos'),x)
def save(name,x,loop=False):
    x=x-np.mean(x)
    if not loop:
        n=min(220,len(x)//10);x[:n]*=np.linspace(0,1,n);x[-n:]*=np.linspace(1,0,n)
    x=np.tanh(x);x=x/max(1,np.max(np.abs(x))/.92)
    write(out/(name+'.wav'),sr,(x*32767).astype(np.int16))
for name,fundamental,tail in [('shot-light',78,.6),('shot-medium',57,.9),('shot-heavy',41,1.25)]:
    t=np.arange(int(sr*1.7))/sr;n=rng.normal(0,1,len(t))
    pressure=np.sin(2*np.pi*(fundamental*t+24*.06*(1-np.exp(-t/.06))))*np.exp(-t/.17)
    crack=n*np.exp(-t/.014)*1.2
    thump=lowpass(n,800)*np.exp(-t/tail)*.8
    save(name,pressure*.72+crack*.4+thump)
t=np.arange(int(sr*2.8))/sr;n=rng.normal(0,1,len(t))
blast=lowpass(n,1200)*np.exp(-t/.45)*1.6+np.sin(2*np.pi*(37*t+1.7*(1-np.exp(-t/.12))))*np.exp(-t/.35)*.65
blast+=lowpass(n,180)*np.exp(-t/1.0)*.7
save('explosion',blast)
t=np.arange(sr)/sr;n=rng.normal(0,1,len(t))
stone=lowpass(n,2600)*np.exp(-t/.12)*.9
for at in [.11,.18,.27,.41]:
    start=int(at*sr);end=min(len(t),start+sr//15);stone[start:end]+=rng.normal(0,.14,end-start)*np.exp(-np.arange(end-start)/800)
save('impact-stone',stone)
steel=sum(np.sin(2*np.pi*f*t+p)*np.exp(-t/(.12+i*.04))*.12 for i,(f,p) in enumerate([(430,.2),(817,1.1),(1263,2.3),(2357,.4)]))
save('impact-steel',steel+n*np.exp(-t/.018)*.35)
t=np.arange(int(sr*.8))/sr;ready=np.zeros_like(t)
for at,gain,freq in [(0,.8,210),(.18,.5,310),(.30,.25,900)]:
    q=np.maximum(0,t-at);ready+=(t>=at)*(np.sin(2*np.pi*freq*q)*.4+lowpass(rng.normal(0,1,len(t)),2200)) *np.exp(-q/.025)*gain
save('reload-ready',ready)
# Integer frequencies/periods make phase-continuous loops, with a low, uneven firing order.
t=np.arange(sr*8)/sr
engine=sum(np.sin(2*np.pi*f*t+p)*g for f,p,g in [(38,0,.42),(76,.3,.22),(114,1.7,.14),(152,2.2,.08),(228,.9,.04)])
engine*=.84+.10*np.sin(2*np.pi*2*t)+.06*np.sin(2*np.pi*3.125*t)
engine+=np.sin(2*np.pi*304*t)*(.025+.012*np.sin(2*np.pi*.5*t))
save('diesel-loop',engine,True)
track=np.zeros_like(t)
for at in np.arange(0,8,1/12):
    q=np.maximum(t-at,0);track+=(t>=at)*np.exp(-q/.009)*(np.sin(2*np.pi*980*q)+.4*np.sin(2*np.pi*1750*q))*.25
save('tracks-loop',track,True)

# Short mechanical transients. Separate seed keeps the existing sound set
# bit-for-bit reproducible when adding a new effect.
rng = np.random.default_rng(88172)


def mechanism(name, duration, clicks, scrape=0.0):
    t = np.arange(round(sr * duration)) / sr
    noise = rng.normal(0, 1, len(t))
    grind = lowpass(noise, 2900) - lowpass(noise, 750)
    signal = grind * np.sin(np.pi * t / duration) ** 4 * scrape
    for offset, pitch, decay, strength in clicks:
        q = np.maximum(0, t - offset)
        contact = (lowpass(noise, 5200) * 0.76 + np.sin(2 * np.pi * pitch * q) * 0.35
                   + np.sin(2 * np.pi * pitch * 2.87 * q) * 0.14)
        signal += (t >= offset) * contact * np.exp(-q / decay) * strength
    save(name, signal)


mechanism('breech', .41, [(0, 138, .049, 1), (.074, 257, .022, .63), (.156, 119, .054, .69)], .13)
mechanism('shell-load', .65, [(0, 480, .037, .46), (.26, 194, .028, .52), (.374, 98, .064, 1.02)], .35)
mechanism('blocked', .35, [(0, 162, .034, 1.05), (.073, 375, .038, .86)], .09)
t = np.arange(round(.47 * sr)) / sr
ring = np.sin(2 * np.pi * (1360 * t - 540 * t * t)) * np.exp(-13 * t)
save('shield', .37 * ring + lowpass(rng.normal(0, 1, len(t)), 1600) * np.exp(-17 * t))
t = np.arange(round(1.18 * sr)) / sr
tail = lowpass(rng.normal(0, 1, len(t)), 290) * np.exp(-t / .29)
save('heavy-pressure', tail * 1.55 + .54 * np.sin(2 * np.pi * (44 * t + 1 - np.exp(-t * 14))) * np.exp(-t * 6))
(out/'PROVENANCE.md').write_text('Original audio synthesized by Scripts/author-audio.py using deterministic noise, filtered pressure transients, metallic resonances and phase-continuous engine harmonics. No third-party recordings. 44.1 kHz mono PCM16. Engine and tracks are 8-second loops; effects fade to zero and peak below full scale.\n')
