import AudioToolbox
import CoreAudio
import Foundation

// MARK: - Utilities

func fail(_ msg: String) -> Never {
  fputs("Error: \(msg)\n", stderr)
  exit(1)
}

// MARK: - CoreAudio helpers

/// Convert a CoreAudio status code to a human-readable error string
func statusToString(_ status: OSStatus) -> String {
  // CoreAudio status codes are often four-char codes (FourChar)
  let data = Data([
    UInt8(truncatingIfNeeded: Int(status) & 0xFF),
    UInt8(truncatingIfNeeded: (Int(status) >> 8) & 0xFF),
    UInt8(truncatingIfNeeded: (Int(status) >> 16) & 0xFF),
    UInt8(truncatingIfNeeded: (Int(status) >> 24) & 0xFF),
  ])
  if let string = String(data: data, encoding: .utf8) {
    let filtered = String(string.filter { $0 != "\0" })
    return filtered.isEmpty ? "unknown error (\(status))" : "\(filtered) (\(status))"
  }
  return "unknown error (\(status))"
}

func getDeviceIDs() -> [AudioDeviceID] {
  var addr = AudioObjectPropertyAddress(
    mSelector: kAudioHardwarePropertyDevices,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )
  var size: UInt32 = 0
  guard
    AudioObjectGetPropertyDataSize(
      AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size
    ) == noErr
  else { return [] }
  let count = Int(size) / MemoryLayout<AudioDeviceID>.size
  var ids = [AudioDeviceID](repeating: 0, count: count)
  guard
    AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids
    ) == noErr
  else { return [] }
  return ids
}

func isOutputDevice(_ id: AudioDeviceID) -> Bool {
  var addr = AudioObjectPropertyAddress(
    mSelector: kAudioDevicePropertyStreams,
    mScope: kAudioObjectPropertyScopeOutput,
    mElement: kAudioObjectPropertyElementMain
  )
  var size: UInt32 = 0
  guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr else { return false }
  return size > 0
}

func deviceName(_ id: AudioDeviceID) -> String {
  var addr = AudioObjectPropertyAddress(
    mSelector: kAudioObjectPropertyName,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )
  var name: Unmanaged<CFString>!
  var size = UInt32(MemoryLayout<Unmanaged<CFString>>.size)
  guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr else {
    return "Unknown"
  }
  return name.takeRetainedValue() as String
}

func deviceUID(_ id: AudioDeviceID) -> String {
  var addr = AudioObjectPropertyAddress(
    mSelector: kAudioDevicePropertyDeviceUID,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )
  var uid: Unmanaged<CFString>!
  var size = UInt32(MemoryLayout<Unmanaged<CFString>>.size)
  guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &uid) == noErr else {
    return ""
  }
  return uid.takeRetainedValue() as String
}

func getDefaultOutput() -> AudioDeviceID {
  var addr = AudioObjectPropertyAddress(
    mSelector: kAudioHardwarePropertyDefaultOutputDevice,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )
  var id: AudioDeviceID = 0
  var size = UInt32(MemoryLayout<AudioDeviceID>.size)
  let status = AudioObjectGetPropertyData(
    AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
  guard status == noErr else {
    fail("could not get default output device: \(statusToString(status))")
  }
  return id
}

func setDefaultOutput(_ id: AudioDeviceID) {
  var addr = AudioObjectPropertyAddress(
    mSelector: kAudioHardwarePropertyDefaultOutputDevice,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )
  var devID = id
  let status = AudioObjectSetPropertyData(
    AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
    UInt32(MemoryLayout<AudioDeviceID>.size), &devID
  )
  guard status == noErr else {
    let uid = deviceUID(id)
    fail(
      "failed to set output device \(uid.isEmpty ? "(unknown UID)" : uid): \(statusToString(status))"
    )
  }
}

// MARK: - Output

func printJSON(_ value: Any) {
  guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
    let str = String(data: data, encoding: .utf8)
  else {
    fail("could not serialize JSON output")
  }
  print(str)
}

func deviceInfo(_ id: AudioDeviceID, index: Int, isDefault: Bool) -> [String: Any] {
  ["index": index, "name": deviceName(id), "uid": deviceUID(id), "default": isDefault]
}

// MARK: - Commands

func printHelp() {
  print(
    """
    aswitch - macOS audio output device switcher

    USAGE:
      audioswitcher [command] [options]

    COMMANDS:
      list           List all output devices (default when no args)
      get            Show the current default output device
      set <device>   Switch default output by index, name, or uid

    OPTIONS:
      -h, --help     Show this help message
      --json         Output as JSON

    DEVICE can be:
      <number>       Device index from list
      <string>       Case-insensitive name substring match
      <uid>          Exact CoreAudio device UID

    EXAMPLES:
      audioswitcher                     List devices
      audioswitcher list --json         List as JSON
      audioswitcher get                 Current device name
      audioswitcher set 2               Switch by index
      audioswitcher set airpods         Switch by name
      audioswitcher set --json airpods  Switch, JSON confirmation
    """)
}

func cmdList(json: Bool, devices: [AudioDeviceID], defaultID: AudioDeviceID) {
  if json {
    let arr = devices.enumerated().map { idx, id in
      deviceInfo(id, index: idx + 1, isDefault: id == defaultID)
    }
    printJSON(arr)
  } else {
    for (idx, id) in devices.enumerated() {
      let marker = id == defaultID ? " *" : ""
      print("\(idx + 1): \(deviceName(id))\(marker)")
    }
  }
}

func cmdGet(json: Bool, devices: [AudioDeviceID], defaultID: AudioDeviceID) {
  guard let idx = devices.firstIndex(of: defaultID) else {
    fail("could not determine current default device")
  }
  if json {
    printJSON(deviceInfo(defaultID, index: idx + 1, isDefault: true))
  } else {
    print(deviceName(defaultID))
  }
}

func resolve(_ query: String, devices: [AudioDeviceID]) -> (AudioDeviceID, Int)? {
  if let num = Int(query) {
    guard num >= 1, num <= devices.count else {
      fail("index out of range (1-\(devices.count))")
    }
    return (devices[num - 1], num)
  }
  // try exact UID match first
  if let idx = devices.firstIndex(where: { deviceUID($0) == query }) {
    return (devices[idx], idx + 1)
  }
  // then case-insensitive name substring
  let lower = query.lowercased()
  let matches = devices.enumerated().filter { deviceName($0.element).lowercased().contains(lower) }
  if let first = matches.first {
    if matches.count > 1 {
      let names = matches.map { "\($0.offset + 1): \(deviceName($0.element))" }.joined(
        separator: ", ")
      fputs("Warning: \(matches.count) devices match \"\(query)\": \(names)\n", stderr)
    }
    return (first.element, first.offset + 1)
  }
  return nil
}

func cmdSet(query: String, json: Bool, devices: [AudioDeviceID], defaultID: AudioDeviceID) {
  guard let (target, idx) = resolve(query, devices: devices) else {
    fail("no device matching \"\(query)\"")
  }
  let alreadyDefault = target == defaultID
  if !alreadyDefault {
    setDefaultOutput(target)
  }
  if json {
    printJSON(deviceInfo(target, index: idx, isDefault: true))
  } else if alreadyDefault {
    print("Already on: \(deviceName(target))")
  } else {
    print("Switched to: \(deviceName(target))")
  }
}

// MARK: - Main

let rawArgs = Array(CommandLine.arguments.dropFirst())
let json = rawArgs.contains("--json")
let args = rawArgs.filter { $0 != "--json" }

if args.contains("-h") || args.contains("--help") {
  printHelp()
  exit(0)
}

let outputDevices = getDeviceIDs().filter(isOutputDevice)
if outputDevices.isEmpty {
  fail("no output devices found")
}
let defaultID = getDefaultOutput()

let command = args.first ?? "list"
let rest = args.dropFirst()

switch command {
case "list":
  cmdList(json: json, devices: outputDevices, defaultID: defaultID)
case "get":
  cmdGet(json: json, devices: outputDevices, defaultID: defaultID)
case "set":
  guard let query = rest.first else { fail("set requires a device argument") }
  cmdSet(query: query, json: json, devices: outputDevices, defaultID: defaultID)
default:
  // bare usage: treat as implicit set (number or name)
  cmdSet(query: command, json: json, devices: outputDevices, defaultID: defaultID)
}
