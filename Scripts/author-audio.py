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
(out/'PROVENANCE.md').write_text('Original audio synthesized by Scripts/author-audio.py using deterministic noise, filtered pressure transients, metallic resonances and phase-continuous engine harmonics. No third-party recordings. 44.1 kHz mono PCM16. Engine and tracks are 8-second loops; effects fade to zero and peak below full scale.\n')
