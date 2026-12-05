"""The app's alarm sounds: real recordings, all free for commercial use with no credit required (credited here anyway):
CC0 from Freesound and OpenGameArt, public-domain music from Wikimedia Commons (US military band recordings, works of
the US government; Musopen's public-domain releases; a 1921 Edison disc). Downloads each preview, cuts the part that loops well, adds a pause where the sound
needs one, peaks it at 0.95 and writes app/Sleepyhead/Sounds/alarm-<name>.caf (IMA4, 44.1 kHz mono, the format the
alarm plays). Scenes are an intro followed by a bed that loops under the voice; the script prints each intro's length,
which AlarmSound.loopFrom must match. Run from the repo root: python3 design/sounds/cut_sounds.py
"""

import hashlib, os, struct, subprocess, tempfile, urllib.request, wave

OUT = "app/Sleepyhead/Sounds"
RATE = 44_100
CACHE = os.path.join(tempfile.gettempdir(), "alarm-sound-cache")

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
    # Funny (4 Dec 2026): wake up laughing.
    ("kazoo", "https://freesound.org/people/msLineOn/sounds/754933/", "754/754933_16341892", 0, 8.55, 0.5),
    ("slidewhistle", "https://freesound.org/people/SamuelGremaud/sounds/517635/", "517/517635_8031303", 0.58, 11.25, 0.3),
    ("rubberchicken", "https://freesound.org/people/mixmasterdylan/sounds/521706/", "521/521706_11550355", 0, 5.2, 0.5),
    ("clownhorn", "https://freesound.org/people/Qvantor/sounds/882290/", "882/882290_19512113", 0, 0.7, 0.6),
    ("boing", "https://freesound.org/people/sdroliasnick/sounds/731263/", "731/731263_15869491", 0, 2.3, 0.8),
    ("sadtrombone", "https://freesound.org/people/kirbydx/sounds/175409/", "175/175409_1326576", 0.18, 4.85, 1.0),
    ("yodel", "https://freesound.org/people/Astounded/sounds/484841/", "484/484841_10201334", 0, 19.55, 0.5),
    # Animals: the whole farm, cut on each call (or the loudest 8 s of a long field recording).
    ("goat", "https://freesound.org/people/Kinoton/sounds/581240/", "581/581240_2247456", 0.33, 2.95, 1.0),
    ("frogs", "https://freesound.org/people/Talasrum/sounds/451635/", "451/451635_9391104", 0.38, 13.78, 0),
    ("cat", "https://freesound.org/people/tuberatanka/sounds/110011/", "110/110011_1537422", 0, 1.54, 1.0),
    ("dog", "https://freesound.org/people/abhisheky948/sounds/625501/", "625/625501_13366994", 0.58, 1.8, 1.0),
    ("ducks", "https://freesound.org/people/OwennewO/sounds/719115/", "719/719115_11244040", 0, 1.25, 0.8),
    ("donkey", "https://freesound.org/people/felix.blume/sounds/246406/", "246/246406_1661766", 67.4, 75.4, 0),
    ("sealion", "https://freesound.org/people/felix.blume/sounds/499564/", "499/499564_1661766", 0.1, 8.1, 0),
    ("owl", "https://freesound.org/people/Gerent/sounds/558398/", "558/558398_556505", 1.18, 3.75, 1.0),
    # Calm, with birds, chimes and melody above. The music pieces fade out over a second rather than stop.
    ("piano", "https://freesound.org/people/danlucaz/sounds/515380/", "515/515380_9996727", 0, 14.77, 0),
    ("guitar", "https://freesound.org/people/EEE3333E/sounds/848704/", "848/848704_17604172", 0, 16.0, 0),
    ("harp", "https://freesound.org/people/younoise/sounds/608955/", "608/608955_2346185", 0.13, 24.15, 0.5, 1.0),
    ("musicbox", "https://freesound.org/people/Flying_Deer_Fx/sounds/369405/", "369/369405_6812364", 0, 24.0, 0.5, 1.0),
    ("rain", "https://freesound.org/people/bastipictures/sounds/243781/", "243/243781_997601", 19.51, 39.51, 0, 0.5),
    ("coffee", "https://freesound.org/people/Cafezz/sounds/333948/", "333/333948_5415212", 0.83, 21.3, 0.3),
    ("ocean", "https://freesound.org/people/YouMightLikeThis/sounds/792231/", "792/792231_16787921", 0, 18.9, 0, 0.5),
    # Nature, more Calm.
    ("thunder", "https://freesound.org/people/LookIMadeAThing/sounds/483904/", "483/483904_3968707", 125.75, 145.75, 0, 0.5),
    ("jungle", "https://freesound.org/people/kyles/sounds/177676/", "177/177676_612689", 65.46, 85.46, 0, 0.5),
    ("campfire", "https://freesound.org/people/europa143/sounds/548142/", "548/548142_12292593", 9.06, 29.06, 0, 0.5),
    ("dawn", "https://freesound.org/people/cdoylee/sounds/628601/", "628/628601_10713817", 15.13, 35.13, 0, 0.5),
    # Engines (4 Dec 2026): something revs, roars or honks.
    ("car", "https://freesound.org/people/timothyd4y/sounds/472610/", "472/472610_288104", 0, 20.0, 0, 0.5),
    ("motorbike", "https://freesound.org/people/golovlev.sound/sounds/632218/", "632/632218_3784464", 0, 18.0, 0, 0.5),
    ("jet", "https://freesound.org/people/Sandermotions/sounds/276296/", "276/276296_1402315", 11.1, 29.1, 0, 0.5),
    ("propeller", "https://freesound.org/people/straget/sounds/403316/", "403/403316_7707368", 0.08, 21.25, 0, 0.5),
    ("helicopter", "https://freesound.org/people/bzamecnik/sounds/348991/", "348/348991_4906921", 32.1, 50.1, 0, 0.5),
    ("racecar", "https://freesound.org/people/huubjeroen/sounds/40168/", "40/40168_190760", 58.65, 73.65, 0, 0.5),
    ("truckhorn", "https://freesound.org/people/ikbenraar/sounds/570603/", "570/570603_754558", 1.08, 16.7, 0),
    ("shiphorn", "https://freesound.org/people/Lord_Tarkus/sounds/777497/", "777/777497_429945", 8.6, 23.6, 0, 0.5),
    ("lawnmower", "https://freesound.org/people/BeroundSound/sounds/696036/", "696/696036_14915641", 58.15, 70.15, 0, 0.5),
    # Everyday: the house wakes you.
    ("kettle", "https://freesound.org/people/blwuens/sounds/515154/", "515/515154_7195972", 3.4, 18.4, 0, 0.5),
    ("microwave", "https://freesound.org/people/martinmih123/sounds/638160/", "638/638160_12739873", 0, 7.04, 0.5),
    ("toaster", "https://freesound.org/people/Squidems/sounds/709969/", "709/709969_3199363", 1.18, 3.15, 1.5),
    ("reversing", "https://freesound.org/people/Qvantor/sounds/882933/", "882/882933_19512113", 0, 4.75, 0.3),
    ("caralarm", "https://freesound.org/people/Dienamyte/sounds/548471/", "548/548471_12285214", 0, 2.5, 0),
    ("doorbell", "https://freesound.org/people/srorie2/sounds/786690/", "786/786690_16816366", 0.03, 5.72, 1.0),
    ("typewriter", "https://freesound.org/people/eZZin/sounds/623435/", "623/623435_2175308", 0.03, 2.95, 0.8),
    ("vacuum", "https://freesound.org/people/J3TTF/sounds/685765/", "685/685765_14328561", 0.08, 13.0, 0),
    ("blender", "https://freesound.org/people/brunoboselli/sounds/479424/", "479/479424_300738", 0, 19.85, 0, 0.5),
    ("vibrate", "https://freesound.org/people/SpliceSound/sounds/369839/", "369/369839_1480854", 0.38, 9.65, 0.5),
    # Retro: games and old tech.
    ("levelup", "https://freesound.org/people/Kenneth_Cooney/sounds/609335/", "609/609335_2770604", 0, 0.4, 1.0),
    ("coin", "https://freesound.org/people/timgormly/sounds/162805/", "162/162805_2578041", 0, 0.37, 0.5),
    ("powerup", "https://freesound.org/people/TheDweebMan/sounds/277214/", "277/277214_5324223", 0, 0.62, 0.8),
    ("chiptune", "https://freesound.org/people/Rolly-SFX/sounds/626274/", "626/626274_6303715", 0, 25.0, 0, 1.0),
    ("rotary", "https://freesound.org/people/AberNStein/sounds/274288/", "274/274288_520609", 0.38, 7.9, 0.5),
    ("dialup", "https://freesound.org/people/wtermini/sounds/546450/", "546/546450_11279746", 1.13, 26.15, 0, 0.5),
    ("gameover", "https://freesound.org/people/Mountain_Man/sounds/382310/", "382/382310_5421751", 0, 1.33, 1.0),
    # Anime: openings written in the style (CC0, OpenGameArt and Freesound), and the sounds of the genre.
    ("animeopening", "https://opengameart.org/content/anime-esque-intro-outro-theme", "https://opengameart.org/sites/default/files/Play%20Now_0.mp3", 0, 25.0, 0, 1.0),
    ("determination", "https://opengameart.org/content/determination-anime-style-music", "https://opengameart.org/sites/default/files/determination.wav", 17.35, 42.35, 0, 1.0),
    ("bossbattle", "https://opengameart.org/content/jrpg-epic-rock-battle-theme-1", "https://opengameart.org/sites/default/files/jrpg_battle_full_0.mp3", 20.2, 45.2, 0, 1.0),
    ("destiny", "https://opengameart.org/content/unchained-destiny-rock", "https://opengameart.org/sites/default/files/unchained_destiny_loop.wav", 3.75, 28.75, 0, 1.0),
    ("jrock", "https://freesound.org/people/Destructo20/sounds/645866/", "645/645866_13444791", 0.15, 25.15, 0, 1.0),
    ("sparkle", "https://freesound.org/people/Qvantor/sounds/877981/", "877/877981_19512113", 0.08, 2.25, 0.8),
    ("charging", "https://freesound.org/people/crashoverride6/sounds/193610/", "193/193610_1274078", 0.03, 8.98, 0.3),
    ("transform", "https://freesound.org/people/qubodup/sounds/856641/", "856/856641_71257", 0, 2.0, 1.0),
    ("schoolchime", "https://freesound.org/people/mpaol2023/sounds/370181/", "370/370181_6430986", 0.03, 6.69, 0.5),
    # Sports.
    ("goalhorn", "https://freesound.org/people/SEF7/sounds/702099/", "702/702099_15203576", 0.38, 20.4, 0, 1.0),
    ("racestart", "https://freesound.org/people/ElevatorFan2020/sounds/881249/", "881/881249_14269391", 0, 4.15, 1.0),
    ("ovation", "https://freesound.org/people/kyles/sounds/455660/", "455/455660_612689", 33.05, 48.05, 0, 0.5),
    ("charge", "https://freesound.org/people/vckhaze/sounds/380695/", "380/380695_167075", 0.08, 2.6, 1.0),
    ("golfclap", "https://freesound.org/people/ShangusBurger/sounds/764045/", "764/764045_11744683", 0, 6.36, 0.5),
    # World.
    ("kyotobell", "https://freesound.org/people/nahmandub/sounds/131348/", "131/131348_1513948", 0, 7.7, 0),
    ("templebells", "https://freesound.org/people/LoopUdu/sounds/271627/", "271/271627_4939125", 0, 8.93, 0),
    ("bagpipes", "https://freesound.org/people/Urkki69/sounds/588640/", "588/588640_12244617", 0, 15.95, 0),
    ("steeldrum", "https://freesound.org/people/animastudios/sounds/458524/", "458/458524_5998216", 0, 9.14, 0),
    ("didgeridoo", "https://freesound.org/people/Thanra/sounds/177292/", "177/177292_2534855", 0.48, 8.89, 0),
    ("gong", "https://freesound.org/people/kerozenne/sounds/803159/", "803/803159_16350347", 0, 20.0, 0, 1.5),
    # Seasonal: a drop for the holidays.
    ("sleighbells", "https://freesound.org/people/se2001/sounds/478601/", "478/478601_8472935", 12.71, 27.71, 0, 0.5),
    ("fireworks", "https://freesound.org/people/Posples/sounds/861407/", "861/861407_17525067", 0, 21.6, 0, 0.5),
    ("witch", "https://freesound.org/people/Yogoorth/sounds/589144/", "589/589144_3730685", 0, 8.95, 0.5),
    ("jinglebells", "https://commons.wikimedia.org/wiki/File:Jingle_Bells_(2020)_-_Starlifter_and_Roots_in_Blue_-_United_States_Air_Force_Band_of_Mid-America.mp3", "https://upload.wikimedia.org/wikipedia/commons/7/72/Jingle_Bells_%282020%29_-_Starlifter_and_Roots_in_Blue_-_United_States_Air_Force_Band_of_Mid-America.mp3", 0.05, 25.05, 0, 1.0),
    ("merrychristmas", "https://commons.wikimedia.org/wiki/File:We_Wish_You_a_Merry_Christmas_(2020)_-_Starlifter_and_Roots_in_Blue_-_United_States_Air_Force_Band_of_Mid-America.mp3", "https://upload.wikimedia.org/wikipedia/commons/6/65/We_Wish_You_a_Merry_Christmas_%282020%29_-_Starlifter_and_Roots_in_Blue_-_United_States_Air_Force_Band_of_Mid-America.mp3", 85.9, 110.9, 0, 1.0),
    ("auldlangsyne", "https://commons.wikimedia.org/wiki/File:%22Auld_Lang_Syne%22_performed_by_the_United_States_Marine_Band.mp3", "https://upload.wikimedia.org/wikipedia/commons/4/46/%22Auld_Lang_Syne%22_performed_by_the_United_States_Marine_Band.mp3", 99.3, 124.3, 0, 1.0),
    ("partyhorn", "https://freesound.org/people/vewiu/sounds/379617/", "379/379617_5698813", 9.3, 17.3, 0.3),
    # Classical, public domain (the loudest 25 s of each).
    ("grieg", "https://commons.wikimedia.org/wiki/File:Grieg_-_Peer_Gynt_Suite_No._1,_Op._46_-_I._Morning_Mood_(Musopen_Symphony).flac", "https://upload.wikimedia.org/wikipedia/commons/c/c2/Grieg_-_Peer_Gynt_Suite_No._1%2C_Op._46_-_I._Morning_Mood_%28Musopen_Symphony%29.flac", 48.75, 73.75, 0, 1.0),
    ("vivaldi", "https://commons.wikimedia.org/wiki/File:Vivaldi_-_Four_Seasons_4_Winter_Air_Force_Strings_-_United_States_Air_Force_Band.mp3", "https://upload.wikimedia.org/wikipedia/commons/0/0e/Vivaldi_-_Four_Seasons_4_Winter_Air_Force_Strings_-_United_States_Air_Force_Band.mp3", 166.25, 191.25, 0, 1.0),
    ("williamtell", "https://commons.wikimedia.org/wiki/File:Gioachino_Rossini,_William_Tell_Overture_(military_band_version,_2000).ogg", "https://upload.wikimedia.org/wikipedia/commons/transcoded/4/43/Gioachino_Rossini%2C_William_Tell_Overture_%28military_band_version%2C_2000%29.ogg/Gioachino_Rossini%2C_William_Tell_Overture_%28military_band_version%2C_2000%29.ogg.mp3", 590.75, 615.75, 0, 1.0),
    ("valkyries", "https://commons.wikimedia.org/wiki/File:Richard_Wagner_-_Ride_of_the_Valkyries.ogg", "https://upload.wikimedia.org/wikipedia/commons/transcoded/2/29/Richard_Wagner_-_Ride_of_the_Valkyries.ogg/Richard_Wagner_-_Ride_of_the_Valkyries.ogg.mp3", 184.15, 209.15, 0, 1.0),
    ("overture1812", "https://commons.wikimedia.org/wiki/File:1812_Overture_-_United_States_Marine_Band.opus", "https://upload.wikimedia.org/wikipedia/commons/transcoded/6/66/1812_Overture_-_United_States_Marine_Band.opus/1812_Overture_-_United_States_Marine_Band.opus.mp3", 676.95, 701.95, 0, 1.0),
    ("mozart", "https://commons.wikimedia.org/wiki/File:Mozart's_Serenade_No._10_%22Grand_Partita%22_-_VII._Finale._Molto_Allegro_-_United_States_Marine_Band.mp3", "https://upload.wikimedia.org/wikipedia/commons/e/e1/Mozart%27s_Serenade_No._10_%22Grand_Partita%22_-_VII._Finale._Molto_Allegro_-_United_States_Marine_Band.mp3", 3.65, 28.65, 0, 1.0),
    # Marches and bugle calls, public domain.
    ("starsstripes", "https://commons.wikimedia.org/wiki/File:Sousa%27s_%22The_Stars_and_Stripes_Forever%22_-_United_States_Marine_Band_(2017).mp3", "https://upload.wikimedia.org/wikipedia/commons/e/ed/Sousa%27s_%22The_Stars_and_Stripes_Forever%22_-_United_States_Marine_Band_%282017%29.mp3", 171.2, 196.2, 0, 1.0),
    ("washingtonpost", "https://commons.wikimedia.org/wiki/File:Sousa%27s_%22The_Washington_Post%22_-_United_States_Marine_Band_(2017).mp3", "https://upload.wikimedia.org/wikipedia/commons/8/8d/Sousa%27s_%22The_Washington_Post%22_-_United_States_Marine_Band_%282017%29.mp3", 46.7, 71.7, 0, 1.0),
    ("drumcadence", "https://commons.wikimedia.org/wiki/File:Drum_Cadence_(2-4_time)_-_Concert_Band_-_United_States_Air_Force_Heritage_of_America_Band.mp3", "https://upload.wikimedia.org/wikipedia/commons/d/d9/Drum_Cadence_%282-4_time%29_-_Concert_Band_-_United_States_Air_Force_Heritage_of_America_Band.mp3", 3.7, 23.7, 0, 1.0),
    ("assembly", "https://commons.wikimedia.org/wiki/File:Assembly_bugle_call.ogg", "https://upload.wikimedia.org/wikipedia/commons/transcoded/2/21/Assembly_bugle_call.ogg/Assembly_bugle_call.ogg.mp3", 0, 8.0, 0.8, 0.3),
    ("messcall", "https://commons.wikimedia.org/wiki/File:Mess_Call.ogg", "https://upload.wikimedia.org/wikipedia/commons/transcoded/8/8c/Mess_Call.ogg/Mess_Call.ogg.mp3", 0, 11.6, 0.8, 0.3),
    # Marching.
    ("marseillaise", "https://commons.wikimedia.org/wiki/File:La_Marseillaise.ogg", "https://upload.wikimedia.org/wikipedia/commons/transcoded/3/30/La_Marseillaise.ogg/La_Marseillaise.ogg.mp3", 0, 21.0, 0.5, 0.5),  # US Navy Band; the opening, to its first pause
    ("snare", "https://freesound.org/people/waldschrat1510/sounds/561814/", "561/561814_12610918", 0, 11.85, 0),
]

# Scenes: your voice, in character. Each is parts in a row: the intro plays once before the voice, the last part is the
# bed that loops under it. name, [(source page, preview, start s, end s), ...]
SCENES = [
    ("radio", [("https://freesound.org/people/plasterbrain/sounds/273159/", "273/273159_4284968", 0, 4.8),
               ("https://freesound.org/people/LilMati/sounds/657754/", "657/657754_6142149", 0, 7.88)]),
    ("stadium", [("https://freesound.org/people/FoolBoyMedia/sounds/397434/", "397/397434_4019029", 0, 20.0)]),
    ("flight", [("https://freesound.org/people/JOHNNYFIVE/sounds/457922/", "457/457922_7197902", 0, 3.92),
                ("https://freesound.org/people/FillSoko/sounds/456092/", "456/456092_3025911", 46.44, 64.44)]),
    ("train", [("https://freesound.org/people/chungus43A/sounds/783824/", "783/783824_12024110", 0, 2.35),
               ("https://freesound.org/people/florianreichelt/sounds/451720/", "451/451720_6253486", 6.5, 21.5)]),
    ("news", [("https://freesound.org/people/Tuben/sounds/272044/", "272/272044_518295", 0, 10.05)]),
    ("gameshow", [("https://freesound.org/people/Stewartcolbourn/sounds/368589/", "368/368589_6772819", 0.68, 2.55),
                  ("https://freesound.org/people/LilMati/sounds/657753/", "657/657753_6142149", 0, 8.0)]),
    ("fanfare", [("https://freesound.org/people/Wagna/sounds/242207/", "242/242207_3271346", 0, 7.85)]),
    ("boxing", [("https://freesound.org/people/craigsmith/sounds/438626/", "438/438626_2524442", 0.08, 14.2)]),
    ("liftoff", [("https://freesound.org/people/giddster/sounds/262551/", "262/262551_1738686", 0, 10.96)]),
]


def piece(work, preview, start, end, fade=0.04):
    """One cut of a recording, peaked at 0.95: 5 ms in and `fade` out, so a loop never clicks."""
    # A Freesound preview path, or the full URL of a file elsewhere (OpenGameArt, Wikimedia Commons).
    url = preview if preview.startswith("http") else f"https://cdn.freesound.org/previews/{preview}-hq.mp3"
    # Cached between runs; no extension, so afconvert reads the real format (a .wav named .mp3 fails).
    src = os.path.join(CACHE, hashlib.md5(url.encode()).hexdigest()[:10] + ".src")
    if not os.path.exists(src):
        os.makedirs(CACHE, exist_ok=True)
        request = urllib.request.Request(url, headers={"User-Agent": "SoundResearch/1.0"})
        with urllib.request.urlopen(request, timeout=120) as response, open(src + ".part", "wb") as out:
            out.write(response.read())
        os.rename(src + ".part", src)
    raw = os.path.join(work, "in.wav")
    subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", src, raw], check=True)
    with wave.open(raw) as w:
        frames = w.readframes(w.getnframes())
    x = [v / 32768 for v in struct.unpack(f"<{len(frames) // 2}h", frames)][int(start * RATE) : int(end * RATE)]
    fade_in, fade_out = int(0.005 * RATE), int(fade * RATE)
    for i in range(fade_in):
        x[i] *= i / fade_in
    for i in range(fade_out):
        x[-1 - i] *= i / fade_out
    peak = max(abs(v) for v in x)
    return [v * 0.95 / peak for v in x]


def write(work, name, x):
    cut = os.path.join(work, f"{name}.wav")
    with wave.open(cut, "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(RATE)
        w.writeframes(struct.pack(f"<{len(x)}h", *(int(v * 32767) for v in x)))
    subprocess.run(["afconvert", "-f", "caff", "-d", "ima4", cut, os.path.join(OUT, f"alarm-{name}.caf")], check=True)


def main():
    work = tempfile.mkdtemp()
    for name, page, preview, start, end, gap, *fade in SOUNDS:
        x = piece(work, preview, start, end, *fade) + [0.0] * int(gap * RATE)
        write(work, name, x)
        print(f"{name}: {len(x) / RATE:.1f} s from {page}")
    for name, parts in SCENES:
        cuts = [piece(work, preview, start, end) for _, preview, start, end in parts]
        x = [v for c in cuts for v in c]
        assert len(x) < 29 * RATE, f"{name} is too long for an alarm"
        write(work, name, x)
        intro = sum(len(c) for c in cuts[:-1]) / RATE
        print(f"{name}: {len(x) / RATE:.1f} s, loops from {intro:.2f} s, from " + ", ".join(p[0] for p in parts))
    kept = {f"alarm-{name}.caf" for name, *_ in SOUNDS + SCENES}
    for old in os.listdir(OUT):
        if old.startswith("alarm-") and old.endswith(".caf") and old not in kept:
            os.remove(os.path.join(OUT, old))


if __name__ == "__main__":
    main()
