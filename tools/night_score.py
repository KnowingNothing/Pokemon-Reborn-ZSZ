"""Original score and synchronized Foley for the night train. All cues are generated locally."""
from pathlib import Path
import subprocess
import tempfile
import wave

import numpy as np

RATE = 22050
TAU = np.pi * 2


def write(path, samples):
    # Keep the game's music setting in charge of overall loudness.
    pcm = np.int16(25000 * samples / max(.5, np.max(np.abs(samples))))
    with wave.open(str(path), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", ""))
        out.writeframes(pcm.astype("<i2").tobytes())


def strike(buf, at, hz, length=.65, kind="metal", gain=.5):
    start = int(at * RATE)
    count = min(int(length * RATE), len(buf) - start)
    if count <= 0:
        return
    t = np.arange(count) / RATE
    p = TAU * hz * t
    modes = {"wood":(1.52, 12), "metal":(2.73, 7), "string":(2., 4.6), "bell":(2.01, 3.5)}
    partial, decay = modes[kind]
    sound = np.sin(p) + .35 * np.sin(p * partial) + .15 * np.sin(p * 4.12) * np.exp(-12*t)
    buf[start:start+count] += gain * sound * np.minimum(t * 600, 1) * np.exp(-decay*t/length)


def score(folder):
    folder.mkdir(exist_ok=True, parents=True)
    rng = np.random.default_rng(1201)
    for name, root, beat, pattern, rain in [
        ("night_train_rain", 146.83, .75, [0,7,12,14,7,3,10,7], .12),
        ("rain_ruins", 130.81, .94, [0,3,7,10,7,0,2,5], .21),
        ("investigation_tension", 110, .66, [0,1,7,3,0,8,7,1], .045),
        ("gym_warm_build", 174.61, .58, [0,4,7,9,5,4,2,7], .025),
    ]:
        duration = beat*48
        t = np.arange(round(RATE*duration))/RATE
        bed = rng.normal(size=len(t))
        buf = rain*np.convolve(bed, np.ones(7)/7, "same")
        for i in range(48):
            note = pattern[(i//2)%8] + (12 if i%4==3 else 0)
            strike(buf, i*beat, root*2**(note/12), beat*2.9, "string", .26 if i%2==0 else .12)
            if i%4==0:
                strike(buf, i*beat, root/2, beat*4, "bell", .23)
            if name=="night_train_rain" or name=="gym_warm_build":
                strike(buf, (i+.52)*beat, 70 if i%2 else 96, .15, "wood", .13)
        buf *= np.minimum(1, np.minimum(t, duration-t)*5)
        write(folder/("bgm_"+name+".wav"), buf)
    rhythms = {
        "knock_glass_2":(810,[0,.23]),"echo_glass":(810,[0,.23,.64,.87]),
        "knock_floor_3":(245,[0,.39,.85]),"knock_hull_3":(75,[0,.39,.90]),
        "knock_pipe_2":(380,[0,.24]),"tape_rescue":(422,[.25,.49,.99,1.53,2.06]),
        "pa_chime":(642,[0,.21]),"pa_chime_rain":(642,[0,.21]),"badge":(523,[0,.12,.26,.46]),
        "lids":(301,[0,.15,.39,.58,.85]),"lights_on":(436,[0,.09,.21,.33,.47]),
        "punch":(490,[0,.04]),"tail_snap":(680,[0]),"door_kick":(84,[0,.08]),
        "spark_small":(1440,[0,.05,.14]),"track_ear":(105,[.2,.48,1.9,2.48,3.0]),
        "throw":(360,[0,.12]),"catch_tick":(617,[0,.085]),"evolve":(440,[0,.18,.36,.59,.86,1.16,1.53,2.0,2.34]),
    }
    for name,(pitch,beats) in rhythms.items():
        buf = np.zeros(int(RATE*(beats[-1]+.68)))
        for i,at in enumerate(beats):
            tune = (1,1.25,1.5,2,2.24)[min(i,4)] if name in ("badge","lights_on","pa_chime","pa_chime_rain","evolve") else 1
            strike(buf,at,pitch*tune*(.62 if name=="tape_rescue" and i>1 else 1),.62, gain=.61)
        if name=="tape_rescue": buf += rng.normal(0,.033,len(buf))*np.exp(-np.arange(len(buf))/RATE*2)
        write(folder/(name+".wav"),buf)
    for name,pitch,loud,length in [
        ("phone_vibrate",86,.04,.55),("pikachu_grumpy",790,.03,.48),("metal_groan",144,.13,1.35),
        ("train_brake_crash",73,.55,1.25),("explosion_distant",46,.39,1.2),
        ("pa_static",340,.65,.49),("rain_wake",91,.39,1.75),("paper",511,.36,.45),
        ("pencil",650,.5,.58),("tape_breath",233,.47,.67),("whistle",1150,.015,.42)]:
        t = np.arange(int(length*RATE))/RATE
        hiss = np.convolve(rng.normal(0,1,len(t)), np.ones(4)/4, "same")
        buf = (.27*np.sin(TAU*pitch*t+13*np.sin(t*13))+loud*hiss)*np.minimum(t*50,1)*np.exp(-t*3/length)
        write(folder/(name+".wav"),buf)
    buf=np.zeros(int(3.7*RATE))
    for i,hz in enumerate((293.66,392,440,392,329.63,293.66)):
        strike(buf,i*.43,hz,.95,"string",.26)
    for at in (.33,.69,1.65):
        strike(buf,at,1050,.25,gain=.18)
    with tempfile.TemporaryDirectory() as tmp:
        speech=Path(tmp)/"mother.wav"
        subprocess.run(["say","-v","Tingting","-r","198","--file-format=WAVE","--data-format=LEI16@22050","-o",str(speech),"快趁热吃"],check=True)
        with wave.open(str(speech)) as f:
            samples=np.frombuffer(f.readframes(f.getnframes()),"<i2").astype(float)/32768
            samples=samples.reshape(-1,f.getnchannels()).mean(axis=1)
        start=int(1.55*RATE)
        n=min(len(samples),len(buf)-start)
        buf[start:start+n]+=.74*samples[:n]
    write(folder/"home_voice.wav",buf)


if __name__=="__main__":
    import sys
    score(Path(sys.argv[1]))
