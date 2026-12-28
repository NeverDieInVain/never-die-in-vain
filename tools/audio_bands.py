"""Objective level check for sound files: length, RMS, peak and the share of energy (dB) in five bands.
Usage: python tools/audio_bands.py "audio/sfx/d_*.wav" ...   (needs numpy, ffmpeg on PATH)"""
import os,glob,subprocess,sys,numpy as np
SR=48000
def dec(p):
    raw=subprocess.run(["ffmpeg","-v","error","-i",p,"-ac","1","-ar",str(SR),"-f","s16le","-"],capture_output=True,stdin=subprocess.DEVNULL).stdout
    return np.frombuffer(raw,dtype=np.int16).astype(float)/32768
def bands(x):
    X=np.abs(np.fft.rfft(x))**2; f=np.fft.rfftfreq(len(x),1/SR); tot=X.sum()+1e-12
    return [10*np.log10(X[(f>=a)&(f<b)].sum()/tot+1e-12) for a,b in [(20,60),(60,150),(150,500),(500,2000),(2000,8000)]]
print("file  len rms peak | band share dB: 20-60 60-150 150-500 0.5-2k 2-8k")
for g in sys.argv[1:]:
  for p in sorted(glob.glob(g)):
    x=dec(p); rms=20*np.log10(np.sqrt(np.mean(x**2))+1e-9); pk=20*np.log10(np.max(np.abs(x))+1e-9)
    print(os.path.basename(p)[:44].ljust(44), "%.2fs rms %.1f pk %.1f |"%(len(x)/SR,rms,pk), " ".join("%.0f"%b for b in bands(x)))
