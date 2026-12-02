"""Rebuilds assets/audio/ from the original CC0 downloads (see docs/audio-credits.md).

Not part of the game. Needs python3 + numpy + ffmpeg, and the source packs
unpacked next to it under the names used below (Kenney packs as impact-sounds/
and rpg-audio/, OpenGameArt archives as x_dl_<archive name>/, single files in
oga/). Writes to out/assets/audio/.
"""
import subprocess,numpy as np,os
SR=44100
OUT='out/assets/audio'
def load(p,ss=None,t=None,af=None):
    cmd=['ffmpeg','-v','error']
    if ss is not None: cmd+=['-ss',str(ss)]
    if t is not None: cmd+=['-t',str(t)]
    cmd+=['-i',p]
    if af: cmd+=['-af',af]
    cmd+=['-ac','1','-ar',str(SR),'-f','f32le','-']
    return np.frombuffer(subprocess.run(cmd,capture_output=True,check=True).stdout,dtype=np.float32).copy()
def peak_norm(x,db): return x*(10**(db/20)/max(1e-9,np.max(np.abs(x))))
def rms_norm(x,db):
    r=np.sqrt(np.mean(x**2)); y=x*(10**(db/20)/max(r,1e-9))
    p=np.max(np.abs(y)); return y if p<0.89 else y*0.89/p
def fades(x,fi=0.005,fo=0.02):
    n=len(x); a=int(fi*SR); b=int(fo*SR)
    if a: x[:a]*=np.linspace(0,1,a)
    if b: x[-b:]*=np.linspace(1,0,b)
    return x
def loopify(x,xf):
    # crossfade the tail over the head so the end runs straight into the start
    n=int(xf*SR); body=x[:-n].copy(); tail=x[-n:]
    t=np.linspace(0,1,n); body[:n]=body[:n]*np.sqrt(t)+tail*np.sqrt(1-t)
    return body
def save(x,rel):
    p=os.path.join(OUT,rel); os.makedirs(os.path.dirname(p),exist_ok=True)
    subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','1','-i','-','-c:a','libvorbis','-q:a','4',p],input=x.astype(np.float32).tobytes(),check=True)
    print(rel, f'{len(x)/SR:.2f}s')
RADIO='highpass=f=350,lowpass=f=2800'
# footsteps
for i in range(5):
    save(fades(peak_norm(load(f'impact-sounds/Audio/footstep_concrete_00{i}.ogg'),-8),0.002,0.01),f'sfx/footstep_0{i+1}.ogg')
save(fades(peak_norm(load('rpg-audio/Audio/cloth1.ogg'),-8)),'sfx/pickup.ogg')
save(fades(peak_norm(load('x_dl_crunch_-_tito/crunch.1.ogg',0.33,0.75),-8),0.01,0.08),'sfx/eat.ogg')
save(fades(peak_norm(load('x_dl_qubodup-bottle-and-drink-sounds/qubodup-bottle-and-drink-sounds/swallow-01.flac'),-8)),'sfx/drink.ogg')
save(fades(peak_norm(load('x_dl_dog/Dog/Dog Bark.wav'),-6)),'sfx/dog_bark.ogg')
save(fades(peak_norm(load('x_dl_dog_0/dog/dog-growl.flac'),-6),0.01,0.06),'sfx/dog_growl.ogg')
save(fades(peak_norm(load('x_dl_dog/Dog/Sad Dog.wav',0,1.6),-8),0.01,0.25),'sfx/dog_whine.ogg')
# radio
save(rms_norm(loopify(load('oga/radio_noise_loop.wav',10,6.5),0.5),-24),'radio/radio_static.ogg')
save(rms_norm(loopify(load('x_dl_4_music_box_tracks_ogg/musicbox3_sad_tune.ogg',0,12.5,RADIO),0.5),-24),'radio/radio_music.ogg')
h=load('x_mature/Free Voice Clips Pack - Mature Female/greetings/hello.wav',af=RADIO+',acrusher=bits=10:mix=0.3')
gap=np.zeros(int(1.4*SR),np.float32)
save(fades(peak_norm(np.concatenate([gap[:SR//4],h,gap,h,gap[:SR//2]]),-10)),'radio/radio_voice.ogg')
# ambient
save(rms_norm(loopify(load('oga/park_ambience_wind.wav',44,33),2.0),-30),'ambient/ambient_day.ogg')
save(rms_norm(load('oga/crickets_1.mp3'),-32),'ambient/ambient_night.ogg')
# stings
save(fades(peak_norm(load('impact-sounds/Audio/impactSoft_heavy_000.ogg',af='lowpass=f=900'),-6),0.002,0.1),'stings/collapse.ogg')
d=load('oga/lonely_mournful_tune_0.ogg',0,6.5); n=int(2.5*SR); d[-n:]*=np.linspace(1,0,n)**2
save(fades(peak_norm(d,-8),0.01,0.05),'stings/death.ogg')
