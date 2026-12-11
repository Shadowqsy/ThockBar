// Compacts a Mechvibes v2 "single" keyboard pack for bundling: keeps only the keystroke
// slices (dropping the silence between them), re-encodes as AAC, and rewrites the timings.
// Usage: swift scripts/compact-pack.swift <source pack dir> <output dir>
import AVFoundation

let args = CommandLine.arguments
guard args.count == 3 else { print("usage: compact-pack <src> <out>"); exit(2) }
let src = URL(fileURLWithPath: args[1]), out = URL(fileURLWithPath: args[2])

let config = try JSONSerialization.jsonObject(with: Data(contentsOf: src.appendingPathComponent("config.json"))) as! [String: Any]
let defs = config["definitions"] as! [String: [String: Any]]
let audioURL = src.appendingPathComponent(config["audio_file"] as! String)

// Decode to mono float.
let file = try AVAudioFile(forReading: audioURL)
let fmt = file.processingFormat
let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(file.length))!
try file.read(into: buf)
let rate = fmt.sampleRate, frames = Int(buf.frameLength), chans = Int(fmt.channelCount)
var mono = [Float](repeating: 0, count: frames)
for c in 0..<chans { let p = buf.floatChannelData![c]; for i in 0..<frames { mono[i] += p[i] / Float(chans) } }

// Unique segments in time order, then lay them out back to back with short gaps.
var segments = Set<[Double]>()
for (code, def) in defs where !code.hasPrefix("Mouse") {
    for pair in (def["timing"] as? [[Double]]) ?? [] where pair.count == 2 { segments.insert(pair) }
}
let ordered = segments.sorted { $0[0] < $1[0] }
let gap = Int(0.03 * rate)
var packed = [Float](repeating: 0, count: gap)
var remap: [[Double]: [Double]] = [:]
for seg in ordered {
    let a = max(0, Int(seg[0] / 1000 * rate)), b = min(frames, Int(seg[1] / 1000 * rate))
    guard b > a else { continue }
    var slice = Array(mono[a..<b])
    let fin = min(slice.count, Int(0.0005 * rate)), fout = min(slice.count, Int(0.003 * rate))
    for i in 0..<fin { slice[i] *= Float(i) / Float(fin) }
    for k in 0..<fout { slice[slice.count - 1 - k] *= Float(k) / Float(fout) }
    let startMs = Double(packed.count) / rate * 1000
    packed += slice
    remap[seg] = [startMs, Double(packed.count) / rate * 1000]
    packed += [Float](repeating: 0, count: gap)
}

// Headroom: AAC overshoots the source's peaks by a dB or two, and some recordings already
// touch full scale, so decoders that clip at 1.0 (Windows Media Foundation) would distort the
// loudest clicks. Bring peaks down to -3 dBFS; playback levels every pack anyway.
let packedPeak = packed.map { abs($0) }.max() ?? 0
if packedPeak > 0.708 { let g = 0.708 / packedPeak; for i in packed.indices { packed[i] *= g } }

// Encode AAC (m4a). ExtAudioFile records encoder priming, so reads line up with the timings.
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let outAudio = out.appendingPathComponent("sound.m4a")
try? FileManager.default.removeItem(at: outAudio)
let monoFmt = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate,
                               AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000]
do {
    let w = try AVAudioFile(forWriting: outAudio, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    let pb = AVAudioPCMBuffer(pcmFormat: monoFmt, frameCapacity: AVAudioFrameCount(packed.count))!
    pb.frameLength = AVAudioFrameCount(packed.count)
    packed.withUnsafeBufferPointer { pb.floatChannelData![0].update(from: $0.baseAddress!, count: packed.count) }
    try w.write(from: pb)
}

// Verify alignment: the decoded file must match the source samples (allowing codec noise).
let check = try AVAudioFile(forReading: outAudio)
let cb = AVAudioPCMBuffer(pcmFormat: check.processingFormat, frameCapacity: AVAudioFrameCount(check.length))!
try check.read(into: cb)
let decoded = Array(UnsafeBufferPointer(start: cb.floatChannelData![0], count: Int(cb.frameLength)))
func corr(_ lag: Int) -> Double {
    var s = 0.0
    for i in stride(from: 2000, to: min(packed.count, decoded.count) - 2000, by: 1) where i + lag >= 0 && i + lag < decoded.count {
        s += Double(packed[i]) * Double(decoded[i + lag])
    }
    return s
}
let bestLag = (-2200...2200).max { corr($0) < corr($1) }!
guard abs(bestLag) <= 2 else { print("ALIGNMENT ERROR: decoded audio is offset by \(bestLag) samples"); exit(1) }

// Rewrite config.
var newDefs: [String: Any] = [:]
for (code, def) in defs where !code.hasPrefix("Mouse") {
    let timing = ((def["timing"] as? [[Double]]) ?? []).compactMap { remap[$0] }.map { $0.map { ($0 * 10).rounded() / 10 } }
    if !timing.isEmpty { newDefs[code] = ["timing": timing] }
}
var newConfig: [String: Any] = [
    "config_version": "2", "id": config["id"] ?? src.lastPathComponent, "name": config["name"] ?? src.lastPathComponent,
    "author": config["author"] ?? "Mechvibes", "definition_method": "single", "audio_file": "sound.m4a",
    "definitions": newDefs,
    "license": "CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)",
    "credit": "Keyboard sounds from Mechvibes (https://mechvibes.com)",
    "changes": "Trimmed to the keystroke sounds and re-encoded as AAC by ThockBar",
]
if let options = config["options"] { newConfig["options"] = options }
let data = try JSONSerialization.data(withJSONObject: newConfig, options: [.prettyPrinted, .sortedKeys])
try data.write(to: out.appendingPathComponent("config.json"))
let size = (try FileManager.default.attributesOfItem(atPath: outAudio.path)[.size] as? Int) ?? 0
print(String(format: "%@: %d segments, %.1fs audio, %d KB, alignment lag %d", src.lastPathComponent, ordered.count,
             Double(packed.count) / rate, size / 1024, bestLag))
