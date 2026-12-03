"""The app's alarm sounds: real recordings from Freesound, all CC0 (public domain: free for commercial use, no credit
required; credited here anyway). Downloads each preview, cuts the part that loops well, adds a pause where the sound
needs one, peaks it at 0.95 and writes app/Sleepyhead/Sounds/alarm-<name>.caf (IMA4, 44.1 kHz mono, the format the
alarm plays). Run from the repo root: python3 design/sounds/cut_sounds.py
"""

import os, struct, subprocess, tempfile, urllib.request, wave

OUT = "app/Sleepyhead/Sounds"
RATE = 44_100

# name, source page, preview, start s, end s, silence after s
SOUNDS = [
    ("classic", "https://freesound.org/people/gecop/sounds/522119/", "522/522119_3562198", 19.1, 31.0, 0),
    ("beeps", "https://freesound.org/people/Dnab55/sounds/128138/", "128/128138_1542160", 0, 8.5, 0),
    ("rooster", "https://freesound.org/people/BenjaminNelan/sounds/435508/", "435/435508_1196020", 0.1, 1.9, 1.1),
    ("reveille", "https://freesound.org/people/trumpetplayer/sounds/651200/", "651/651200_4772755", 0, 21.5, 0.5),
    ("horn", "https://freesound.org/people/jacksonacademyashmore/sounds/414208/", "414/414208_6938106", 0, 1.62, 0.9),
    ("birds", "https://freesound.org/people/Lizardhood/sounds/427040/", "427/427040_5459890", 0, 20.3, 0),
    ("chimes", "https://freesound.org/people/newagesoup/sounds/400809/", "400/400809_4067257", 0.1, 7.4, 0),
    ("melody", "https://freesound.org/people/xkeril/sounds/753346/", "753/753346_13504080", 0, 10.1, 0),
    # Hardcore, the kinds Alarmy calls its loudest (Air Raid, Fire Alarm, End of the World...). Cut on the cycle
    # measured from the loudness envelope, quiet point to quiet point.
    ("airraid", "https://freesound.org/people/FusionWolf3740/sounds/570464/", "570/570464_12079317", 11.83, 35.33, 0),
    ("redalert", "https://freesound.org/people/Kinoton/sounds/420661/", "420/420661_2247456", 0.67, 7.69, 0),
    ("firebell", "https://freesound.org/people/msx2plus/sounds/678345/", "678/678345_14784311", 0, 3.9, 0),
    ("smoke", "https://freesound.org/people/SpliceSound/sounds/369848/", "369/369848_1480854", 3.47, 7.48, 0),
    ("evacuation", "https://freesound.org/people/Latranz/sounds/520200/", "520/520200_6767177", 1.44, 6.97, 0),
    ("meltdown", "https://freesound.org/people/radio_illuminati/sounds/206141/", "206/206141_3863800", 5.38, 16.46, 0),
    ("referee", "https://freesound.org/people/SpliceSound/sounds/218318/", "218/218318_1480854", 0, 1.0, 0.5),
]


def main():
    work = tempfile.mkdtemp()
    for old in os.listdir(OUT):
        if old.startswith("alarm-") and old.endswith(".caf"):
            os.remove(os.path.join(OUT, old))
    for name, page, preview, start, end, gap in SOUNDS:
        mp3, raw, cut = (os.path.join(work, f"{name}.{ext}") for ext in ("mp3", "raw.wav", "wav"))
        urllib.request.urlretrieve(f"https://cdn.freesound.org/previews/{preview}-hq.mp3", mp3)
        subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", mp3, raw], check=True)
        with wave.open(raw) as w:
            frames = w.readframes(w.getnframes())
        x = [v / 32768 for v in struct.unpack(f"<{len(frames) // 2}h", frames)][int(start * RATE) : int(end * RATE)]
        # 5 ms in and 40 ms out, so the loop never clicks.
        fade_in, fade_out = int(0.005 * RATE), int(0.04 * RATE)
        for i in range(fade_in):
            x[i] *= i / fade_in
        for i in range(fade_out):
            x[-1 - i] *= i / fade_out
        peak = max(abs(v) for v in x)
        x = [v * 0.95 / peak for v in x] + [0.0] * int(gap * RATE)
        with wave.open(cut, "wb") as w:
            w.setnchannels(1), w.setsampwidth(2), w.setframerate(RATE)
            w.writeframes(struct.pack(f"<{len(x)}h", *(int(v * 32767) for v in x)))
        caf = os.path.join(OUT, f"alarm-{name}.caf")
        subprocess.run(["afconvert", "-f", "caff", "-d", "ima4", cut, caf], check=True)
        print(f"{name}: {len(x) / RATE:.1f} s from {page}")


if __name__ == "__main__":
    main()
