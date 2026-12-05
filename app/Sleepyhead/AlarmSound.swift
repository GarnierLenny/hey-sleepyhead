import AVFoundation
import Accelerate

/// The sounds that come with the app, real CC0 or public-domain recordings cut by design/sounds/cut_sounds.py: for a night without a
/// recording, or under one.
nonisolated enum AlarmSound: String, CaseIterable, Identifiable, Codable {
  case classic, beeps, rooster, reveille
  case radio, stadium, flight, train, news, gameShow = "gameshow", fanfare, boxing, liftoff
  case kazoo, slideWhistle = "slidewhistle", rubberChicken = "rubberchicken", clownHorn = "clownhorn", boing
  case sadTrombone = "sadtrombone", yodel
  case goat, frogs, cat, dog, ducks, donkey, seaLion = "sealion", owl
  case car, motorbike, jet, propeller, helicopter, raceCar = "racecar", truckHorn = "truckhorn", shipHorn = "shiphorn", lawnMower = "lawnmower"
  case kettle, microwave, toaster, reversing, carAlarm = "caralarm", doorbell, typewriter, vacuum, blender, vibrate
  case levelUp = "levelup", coin, powerUp = "powerup", chiptune, rotary, dialUp = "dialup", gameOver = "gameover"
  case animeOpening = "animeopening", determination, bossBattle = "bossbattle", destiny, jrock, sparkle, charging, transform, schoolChime = "schoolchime"
  case goalHorn = "goalhorn", raceStart = "racestart", ovation, charge, golfClap = "golfclap"
  case grieg, vivaldi, williamTell = "williamtell", valkyries, overture1812, mozart
  case starsStripes = "starsstripes", washingtonPost = "washingtonpost", drumCadence = "drumcadence", snare, assembly
  case messCall = "messcall", marseillaise
  case jingleBells = "jinglebells", merryChristmas = "merrychristmas", auldLangSyne = "auldlangsyne", sleighBells = "sleighbells"
  case fireworks, witch, partyHorn = "partyhorn"
  case kyotoBell = "kyotobell", templeBells = "templebells", bagpipes, steelDrum = "steeldrum", didgeridoo, gong
  case birds, chimes, melody, piano, guitar, harp, musicBox = "musicbox", rain, coffee, ocean
  case thunder, jungle, campfire, dawn
  case horn, airRaid = "airraid", redAlert = "redalert", fireBell = "firebell", smoke, evacuation, meltdown, referee

  /// The sound menu's themes, in the order it shows them. Classic is free; the rest is Plus, all of it heard first.
  enum Kind: String, CaseIterable {
    case classic = "Classic", scenes = "Scenes", funny = "Funny", animals = "Animals", engines = "Engines", everyday = "Everyday"
    case retro = "Retro", anime = "Anime", sports = "Sports", classical = "Classical", marching = "Marching"
    case seasonal = "Seasonal", world = "World", calm = "Calm", hardcore = "Hardcore"
  }

  var kind: Kind {
    switch self {
    case .classic, .beeps, .rooster, .reveille: .classic
    case .radio, .stadium, .flight, .train, .news, .gameShow, .fanfare, .boxing, .liftoff: .scenes
    case .kazoo, .slideWhistle, .rubberChicken, .clownHorn, .boing, .sadTrombone, .yodel: .funny
    case .goat, .frogs, .cat, .dog, .ducks, .donkey, .seaLion, .owl: .animals
    case .car, .motorbike, .jet, .propeller, .helicopter, .raceCar, .truckHorn, .shipHorn, .lawnMower: .engines
    case .kettle, .microwave, .toaster, .reversing, .carAlarm, .doorbell, .typewriter, .vacuum, .blender, .vibrate: .everyday
    case .levelUp, .coin, .powerUp, .chiptune, .rotary, .dialUp, .gameOver: .retro
    case .animeOpening, .determination, .bossBattle, .destiny, .jrock, .sparkle, .charging, .transform, .schoolChime: .anime
    case .goalHorn, .raceStart, .ovation, .charge, .golfClap: .sports
    case .grieg, .vivaldi, .williamTell, .valkyries, .overture1812, .mozart: .classical
    case .starsStripes, .washingtonPost, .drumCadence, .snare, .assembly, .messCall, .marseillaise: .marching
    case .jingleBells, .merryChristmas, .auldLangSyne, .sleighBells, .fireworks, .witch, .partyHorn: .seasonal
    case .kyotoBell, .templeBells, .bagpipes, .steelDrum, .didgeridoo, .gong: .world
    case .birds, .chimes, .melody, .piano, .guitar, .harp, .musicBox, .rain, .coffee, .ocean, .thunder, .jungle, .campfire, .dawn: .calm
    case .horn, .airRaid, .redAlert, .fireBell, .smoke, .evacuation, .meltdown, .referee: .hardcore
    }
  }

  /// Where the sound starts again when it loops under a long voice: a scene's intro plays once, then only its bed
  /// loops. The intro lengths cut_sounds.py prints.
  var loopFrom: Double {
    switch self {
    case .radio: 4.80
    case .flight: 3.92
    case .train: 2.35
    case .gameShow: 1.87
    default: 0
    }
  }

  /// How long the sound plays alone before the voice comes in: a scene sets the stage first.
  var lead: Double {
    kind == .scenes ? (loopFrom > 0 ? loopFrom : 2.5) : 0.6
  }

  var id: String { rawValue }
  var name: String {
    switch self {
    case .horn: "Air horn"
    case .airRaid: "Air raid"
    case .redAlert: "Red alert"
    case .fireBell: "Fire bell"
    case .smoke: "Smoke alarm"
    case .radio: "Radio show"
    case .flight: "Flight captain"
    case .train: "Train station"
    case .news: "Morning news"
    case .gameShow: "Game show"
    case .fanfare: "Royal fanfare"
    case .boxing: "Boxing ring"
    case .liftoff: "Lift-off"
    case .slideWhistle: "Slide whistle"
    case .rubberChicken: "Rubber chicken"
    case .clownHorn: "Clown horn"
    case .sadTrombone: "Sad trombone"
    case .seaLion: "Sea lion"
    case .musicBox: "Music box"
    case .rain: "Rain on the window"
    case .coffee: "Coffee machine"
    case .marseillaise: "La Marseillaise"
    case .overture1812: "1812 Overture"
    case .mozart: "Mozart finale"
    case .starsStripes: "Stars and Stripes"
    case .washingtonPost: "Washington Post march"
    case .drumCadence: "Drum cadence"
    case .jingleBells: "Jingle Bells"
    case .merryChristmas: "Merry Christmas"
    case .auldLangSyne: "Auld Lang Syne"
    case .thunder: "Thunderstorm"
    case .jungle: "Jungle morning"
    case .dawn: "Dawn chorus"
    case .car: "Engine start"
    case .jet: "Fighter jet"
    case .propeller: "Propeller plane"
    case .raceCar: "Race track"
    case .truckHorn: "Truck horn"
    case .shipHorn: "Ship's horn"
    case .lawnMower: "Lawn mower"
    case .reversing: "Truck reversing"
    case .carAlarm: "Car alarm"
    case .vacuum: "Vacuum cleaner"
    case .vibrate: "Phone on the table"
    case .levelUp: "Level up"
    case .powerUp: "Power-up"
    case .rotary: "Rotary phone"
    case .dialUp: "Dial-up"
    case .gameOver: "Game over"
    case .animeOpening: "Anime opening"
    case .bossBattle: "Boss battle"
    case .destiny: "Unchained destiny"
    case .jrock: "J-rock guitar"
    case .sparkle: "Magic sparkle"
    case .charging: "Powering up"
    case .transform: "Transformation"
    case .schoolChime: "School chime"
    case .goalHorn: "Goal horn"
    case .raceStart: "Race start"
    case .ovation: "Standing ovation"
    case .charge: "Charge!"
    case .golfClap: "Golf clap"
    case .kyotoBell: "Kyoto temple bell"
    case .templeBells: "Temple bells"
    case .steelDrum: "Steel drum"
    case .sleighBells: "Sleigh bells"
    case .witch: "Witch's laugh"
    case .partyHorn: "Party horn"
    case .snare: "Snare drum"
    case .grieg: "Morning Mood"
    case .vivaldi: "Vivaldi's Winter"
    case .williamTell: "William Tell"
    case .valkyries: "Ride of the Valkyries"
    case .assembly: "Assembly call"
    case .messCall: "Mess call"
    default: rawValue.capitalized
    }
  }
  var emoji: String {
    switch self {
    case .classic: "🔔"
    case .beeps: "📟"
    case .rooster: "🐓"
    case .horn: "📯"
    case .reveille: "🎺"
    case .birds: "🐦"
    case .chimes: "🎐"
    case .melody: "🎶"
    case .airRaid: "🚨"
    case .redAlert: "🔴"
    case .fireBell: "🧯"
    case .smoke: "💨"
    case .evacuation: "🏃"
    case .meltdown: "☢️"
    case .referee: "🟨"
    case .radio: "📻"
    case .stadium: "🏟️"
    case .flight: "✈️"
    case .train: "🚉"
    case .news: "📺"
    case .gameShow: "🎤"
    case .fanfare: "👑"
    case .boxing: "🥊"
    case .liftoff: "🚀"
    case .kazoo: "🥳"
    case .slideWhistle: "🪈"
    case .rubberChicken: "🐔"
    case .clownHorn: "🤡"
    case .boing: "🦘"
    case .sadTrombone: "😩"
    case .yodel: "🏔️"
    case .goat: "🐐"
    case .frogs: "🐸"
    case .cat: "🐱"
    case .dog: "🐶"
    case .ducks: "🦆"
    case .donkey: "🫏"
    case .seaLion: "🦭"
    case .owl: "🦉"
    case .piano: "🎹"
    case .guitar: "🎸"
    case .harp: "✨"
    case .musicBox: "🎠"
    case .rain: "🌧️"
    case .coffee: "☕"
    case .ocean: "🌊"
    case .marseillaise: "🇫🇷"
    case .overture1812: "💣"
    case .mozart: "🎻"
    case .starsStripes: "🇺🇸"
    case .washingtonPost: "🪖"
    case .drumCadence: "🪘"
    case .jingleBells: "🎄"
    case .merryChristmas: "🎅"
    case .auldLangSyne: "🥂"
    case .thunder: "⛈️"
    case .jungle: "🌴"
    case .campfire: "🔥"
    case .dawn: "🌅"
    case .car: "🏎️"
    case .motorbike: "🏍️"
    case .jet: "🛫"
    case .propeller: "🛩️"
    case .helicopter: "🚁"
    case .raceCar: "🏁"
    case .truckHorn: "🚚"
    case .shipHorn: "🚢"
    case .lawnMower: "🌱"
    case .kettle: "🫖"
    case .microwave: "🍲"
    case .toaster: "🍞"
    case .reversing: "🚛"
    case .carAlarm: "🚗"
    case .doorbell: "🚪"
    case .typewriter: "📝"
    case .vacuum: "🧹"
    case .blender: "🥤"
    case .vibrate: "📳"
    case .levelUp: "⬆️"
    case .coin: "🪙"
    case .powerUp: "🍄"
    case .chiptune: "👾"
    case .rotary: "☎️"
    case .dialUp: "💾"
    case .gameOver: "🕹️"
    case .animeOpening: "🌸"
    case .determination: "💥"
    case .bossBattle: "⚔️"
    case .destiny: "🌠"
    case .jrock: "🤘"
    case .sparkle: "🪄"
    case .charging: "⚡"
    case .transform: "💫"
    case .schoolChime: "🏫"
    case .goalHorn: "🥅"
    case .raceStart: "🚦"
    case .ovation: "👏"
    case .charge: "📣"
    case .golfClap: "⛳"
    case .kyotoBell: "⛩️"
    case .templeBells: "🛕"
    case .bagpipes: "🏰"
    case .steelDrum: "🏝️"
    case .didgeridoo: "🪃"
    case .gong: "🧘"
    case .sleighBells: "🛷"
    case .fireworks: "🎆"
    case .witch: "🧙"
    case .partyHorn: "🎉"
    case .snare: "🥁"
    case .grieg: "🌄"
    case .vivaldi: "❄️"
    case .williamTell: "🏇"
    case .valkyries: "🐎"
    case .assembly: "🎖️"
    case .messCall: "🍽️"
    }
  }
  var url: URL? {
    Bundle.main.url(forResource: "alarm-\(rawValue)", withExtension: "caf")
      ?? Bundle.main.url(forResource: "alarm-\(rawValue)", withExtension: "caf", subdirectory: "Sounds")
  }

  /// Every sound ships with its file, and a scene's loop point falls inside it.
  static func check() {
    for sound in allCases {
      guard let url = sound.url, let file = try? AVAudioFile(forReading: url) else {
        assertionFailure("\(sound) has no sound file")
        continue
      }
      assert(sound.loopFrom < Double(file.length) / file.processingFormat.sampleRate, "\(sound) loops past its end")
    }
    // Saturation: clean stays clean, blown out stays under full scale and gets louder on average.
    let tone = (0..<4410).map { sinf(Float($0) * 0.05) * 0.5 }
    let clean = saturated(tone, amount: 0, rate: 44_100)
    let hot = saturated(tone, amount: 1, rate: 44_100)
    assert(abs(vDSP.maximumMagnitude(clean) - 0.95) < 0.001)
    assert(vDSP.maximumMagnitude(hot) <= 0.951)
    assert(vDSP.rootMeanSquare(hot) > vDSP.rootMeanSquare(clean) * 1.2)
    let hush = (0..<4410).map { sinf(Float($0) * 0.05) * 0.004 } + tone  // a quiet breath, then the voice
    let gated = saturated(hush, amount: 1, rate: 44_100)
    assert(vDSP.maximumMagnitude(Array(gated[0..<3000])) < 0.05)  // the breath stays quiet
    // The bars follow the same curve.
    assert(driven(0.5, amount: 0) == 0.5)
    assert(abs(driven(1, amount: 1) - 1) < 0.001)
    assert(driven(0.3, amount: 1) > 0.9 && driven(0.3, amount: 0.25) > 0.3)
    assert(driven(0.01, amount: 1) == 0.01)
  }

  /// Your voice over this sound: the sound alone for a beat, then quieter under your words, then alone again.
  /// Kept under 30 seconds: past that, iOS swaps an alarm's sound for its default tone.
  func under(_ voice: URL) throws -> URL {
    guard let url else { throw ApiError(code: "no_sound") }
    let voiceFile = try AVAudioFile(forReading: voice)
    let rate = voiceFile.processingFormat.sampleRate
    let words = try Self.samples(voiceFile)
    let bedFile = try AVAudioFile(forReading: url)
    var bed = try Self.samples(bedFile)
    if bedFile.processingFormat.sampleRate != rate { bed = Self.resample(bed, by: rate / bedFile.processingFormat.sampleRate) }
    guard !words.isEmpty, !bed.isEmpty else { throw ApiError(code: "empty_recording") }

    let spoken = Double(words.count) / rate
    let tail = min(1.2, max(0, 29.5 - spoken))
    let lead = min(self.lead, max(0, 29.5 - spoken - tail))
    let start = Int(lead * rate)
    let fade = Int(0.05 * rate)
    // A scene's intro plays once; after it, only its bed loops.
    let loopStart = min(Int(loopFrom * rate), bed.count - 1)
    var out = [Float](repeating: 0, count: start + words.count + Int(tail * rate))
    for i in out.indices {
      // 1 outside the words, 0.3 under them, with 50 ms slopes so the sound doesn't jump.
      let into = min(i - start, start + words.count - i)
      let duck: Float = into <= 0 ? 1 : into >= fade ? 0.3 : 1 - 0.7 * Float(into) / Float(fade)
      let spokenSample = i >= start && i < start + words.count ? words[i - start] : 0
      out[i] = bed[i < bed.count ? i : loopStart + (i - bed.count) % (bed.count - loopStart)] * duck + spokenSample
    }
    let peak = vDSP.maximumMagnitude(out)
    if peak > 0 { vDSP.multiply(0.95 / peak, out, result: &out) }
    return try Self.write(out, rate: rate, name: "mix")
  }

  /// Your voice, saturated: `amount` 0 is clean, 1 is blown out. A new file; the clean take is left as it is.
  static func saturate(_ voice: URL, amount: Double) throws -> URL {
    let file = try AVAudioFile(forReading: voice)
    let rate = file.processingFormat.sampleRate
    let clean = try samples(file)
    guard !clean.isEmpty else { throw ApiError(code: "empty_recording") }
    return try write(saturated(clean, amount: Float(amount), rate: rate), rate: rate, name: "voice-hot")
  }

  /// Soft clipping: the voice pushed into a tanh curve, harder as `amount` grows, the way a mic sounds when you shout
  /// into it. Breaths and room noise between words would come up with it, so below speaking level the clean take
  /// shows through.
  static func saturated(_ input: [Float], amount: Float, rate: Double) -> [Float] {
    let peak = vDSP.maximumMagnitude(input)
    guard peak > 0 else { return input }
    let clean = vDSP.multiply(1 / peak, input)  // full scale first: the same drive means the same sound for any take
    guard amount > 0 else { return vDSP.multiply(0.95, clean) }
    let drive = powf(40, amount)
    let hot = vDSP.multiply(1 / tanhf(drive), vForce.tanh(vDSP.multiply(drive, clean)))
    let hop = max(1, Int(rate * 0.02))
    let levels = stride(from: 0, to: clean.count, by: hop).map { start in
      sqrtf(vDSP.meanSquare(clean[start..<min(start + hop, clean.count)]))
    }
    var out = [Float](repeating: 0, count: clean.count)
    for i in out.indices {
      // The level of the voice here, between two 20 ms readings, and how much of the hot take it lets through.
      let pos = Float(i) / Float(hop) - 0.5
      let below = Int(pos.rounded(.down))
      let a = levels[min(levels.count - 1, max(0, below))]
      let b = levels[min(levels.count - 1, max(0, below + 1))]
      let level = a + (b - a) * (pos - Float(below))
      let speaking = min(1, max(0, (level - 0.02) / 0.06))
      out[i] = clean[i] + (hot[i] - clean[i]) * speaking
    }
    let outPeak = vDSP.maximumMagnitude(out)
    return outPeak > 0 ? vDSP.multiply(0.95 / outPeak, out) : out
  }

  /// The take as `count` bars, each its loudest moment, the loudest bar 1.
  static func bars(_ url: URL, count: Int) throws -> [Float] {
    let x = try samples(AVAudioFile(forReading: url))
    guard !x.isEmpty, count > 0 else { return [] }
    let size = max(1, x.count / count)
    let peaks = (0..<count).map { i in
      let start = min(i * size, x.count - 1)
      return vDSP.maximumMagnitude(x[start..<min(start + size, x.count)])
    }
    let top = peaks.max() ?? 0
    return top > 0 ? peaks.map { $0 / top } : peaks
  }

  /// The push `saturated` gives the audio, on one level between 0 and 1: how a bar of the take looks once saturated.
  /// Quiet bars rise, loud ones flatten against the top, and the quietest (breath, room) stay where they are.
  static func driven(_ level: Float, amount: Float) -> Float {
    guard amount > 0 else { return level }
    let drive = powf(40, amount)
    let hot = tanhf(drive * level) / tanhf(drive)
    let speaking = min(1, max(0, (level - 0.02) / 0.06))
    return level + (hot - level) * speaking
  }

  /// Samples into a small IMA4 .caf, the format alarms play, in the temporary folder.
  private static func write(_ out: [Float], rate: Double, name: String) throws -> URL {
    guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(out.count)),
      let channel = buffer.floatChannelData?[0]
    else { throw ApiError(code: "empty_recording") }
    buffer.frameLength = AVAudioFrameCount(out.count)
    out.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: out.count) }
    let file = URL.temporaryDirectory.appending(path: "\(name)-\(UUID().uuidString.prefix(8)).caf")
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1]
    let writer = try AVAudioFile(forWriting: file, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    try writer.write(from: buffer)
    return file
  }

  /// The first channel of a file, as floats.
  private static func samples(_ file: AVAudioFile) throws -> [Float] {
    guard file.length > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { return [] }
    try file.read(into: buffer)
    guard let channel = buffer.floatChannelData?[0] else { return [] }
    return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
  }

  /// Linear resampling: fine for these sounds, in the rare case the voice wasn't 44.1 kHz.
  private static func resample(_ input: [Float], by ratio: Double) -> [Float] {
    let count = Int(Double(input.count) * ratio)
    return (0..<count).map { i in
      let x = Double(i) / ratio
      let j = min(Int(x), input.count - 1)
      let k = min(j + 1, input.count - 1)
      return input[j] + Float(x - Double(j)) * (input[k] - input[j])
    }
  }
}
