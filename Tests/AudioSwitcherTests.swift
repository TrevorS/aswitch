import Foundation
import XCTest

final class AudioSwitcherTests: XCTestCase {
  let binary: URL = {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent(".build/debug/audioswitcher")
  }()

  func exec(_ args: [String] = []) throws -> (stdout: String, stderr: String, status: Int32) {
    let proc = Process()
    proc.executableURL = binary
    proc.arguments = args
    let out = Pipe()
    let err = Pipe()
    proc.standardOutput = out
    proc.standardError = err
    try proc.run()
    proc.waitUntilExit()
    return (
      String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "",
      String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "",
      proc.terminationStatus
    )
  }

  func json(_ args: [String]) throws -> Any {
    let result = try exec(args)
    XCTAssertEqual(result.status, 0)
    let data = result.stdout.data(using: .utf8)!
    return try JSONSerialization.jsonObject(with: data)
  }

  // MARK: - List

  func testListDefault() throws {
    let result = try exec()
    XCTAssertEqual(result.status, 0)
    let lines = result.stdout.split(separator: "\n")
    XCTAssertGreaterThan(lines.count, 0)
    XCTAssertTrue(lines[0].contains(": "))
  }

  func testListExplicit() throws {
    let result = try exec(["list"])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(result.stdout.contains(": "))
  }

  func testListShowsDefaultMarker() throws {
    let result = try exec()
    let defaults = result.stdout.split(separator: "\n").filter { $0.contains("*") }
    XCTAssertEqual(defaults.count, 1)
  }

  func testListNumbering() throws {
    let result = try exec()
    let lines = result.stdout.split(separator: "\n")
    for (idx, line) in lines.enumerated() {
      XCTAssertTrue(line.hasPrefix("\(idx + 1): "), "Expected \(idx + 1): prefix, got: \(line)")
    }
  }

  // MARK: - List JSON

  func testListJSON() throws {
    let arr = try json(["list", "--json"]) as! [[String: Any]]
    XCTAssertGreaterThan(arr.count, 0)
    let first = arr[0]
    XCTAssertNotNil(first["name"])
    XCTAssertNotNil(first["index"])
    XCTAssertNotNil(first["uid"])
    XCTAssertNotNil(first["default"])
  }

  func testListJSONHasExactlyOneDefault() throws {
    let arr = try json(["list", "--json"]) as! [[String: Any]]
    let defaults = arr.filter { $0["default"] as? Bool == true }
    XCTAssertEqual(defaults.count, 1)
  }

  func testListJSONUIDsAreNonEmpty() throws {
    let arr = try json(["list", "--json"]) as! [[String: Any]]
    for device in arr {
      let uid = device["uid"] as? String ?? ""
      XCTAssertFalse(uid.isEmpty, "Device UID should not be empty")
    }
  }

  // MARK: - Get

  func testGet() throws {
    let result = try exec(["get"])
    XCTAssertEqual(result.status, 0)
    XCTAssertFalse(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
  }

  func testGetJSON() throws {
    let obj = try json(["get", "--json"]) as! [String: Any]
    XCTAssertNotNil(obj["name"])
    XCTAssertNotNil(obj["uid"])
    XCTAssertNotNil(obj["index"])
    XCTAssertEqual(obj["default"] as? Bool, true)
  }

  func testGetMatchesListDefault() throws {
    let getName = try exec(["get"])
    let listResult = try exec()
    let defaultLine = listResult.stdout.split(separator: "\n").first { $0.contains("*") }!
    XCTAssertTrue(
      String(defaultLine).contains(getName.stdout.trimmingCharacters(in: .whitespacesAndNewlines)))
  }

  // MARK: - Set

  func testSetByIndex() throws {
    let result = try exec(["set", "1"])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(
      result.stdout.contains("Switched to:") || result.stdout.contains("Already on:"))
  }

  func testSetByName() throws {
    let getName = try exec(["get"])
    let name = getName.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    let fragment = String(name.prefix(4))
    guard fragment.count >= 2 else { return }
    let result = try exec(["set", fragment])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(
      result.stdout.contains("Switched to:") || result.stdout.contains("Already on:"))
  }

  func testSetByUID() throws {
    let obj = try json(["get", "--json"]) as! [String: Any]
    let uid = obj["uid"] as! String
    let result = try exec(["set", uid])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(
      result.stdout.contains("Switched to:") || result.stdout.contains("Already on:"))
  }

  func testSetJSON() throws {
    let obj = try json(["set", "--json", "1"]) as! [String: Any]
    XCTAssertNotNil(obj["name"])
    XCTAssertNotNil(obj["uid"])
    XCTAssertNotNil(obj["index"])
    XCTAssertEqual(obj["default"] as? Bool, true)
  }

  func testBareSetStillWorks() throws {
    let result = try exec(["1"])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(
      result.stdout.contains("Switched to:") || result.stdout.contains("Already on:"))
  }

  func testSetToCurrentDeviceSaysAlreadyOn() throws {
    // Get current device name
    let current = try exec(["get"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    // Set to exact same device
    let result = try exec(["set", current])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(
      result.stdout.contains("Already on:"), "Expected 'Already on:' when setting to current device"
    )
  }

  // MARK: - Help

  func testHelp() throws {
    let result = try exec(["--help"])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(result.stdout.contains("USAGE"))
    XCTAssertTrue(result.stdout.contains("COMMANDS"))
  }

  func testHelpShort() throws {
    let result = try exec(["-h"])
    XCTAssertEqual(result.status, 0)
    XCTAssertTrue(result.stdout.contains("USAGE"))
  }

  // MARK: - Errors

  func testInvalidIndexExitsNonZero() throws {
    let result = try exec(["set", "999"])
    XCTAssertNotEqual(result.status, 0)
    XCTAssertTrue(result.stderr.contains("out of range"))
  }

  func testZeroIndexExitsNonZero() throws {
    let result = try exec(["set", "0"])
    XCTAssertNotEqual(result.status, 0)
  }

  func testNoMatchExitsNonZero() throws {
    let result = try exec(["set", "zzz_no_such_device_zzz"])
    XCTAssertNotEqual(result.status, 0)
    XCTAssertTrue(result.stderr.contains("no device matching"))
  }

  func testSetMissingArgExitsNonZero() throws {
    let result = try exec(["set"])
    XCTAssertNotEqual(result.status, 0)
    XCTAssertTrue(result.stderr.contains("requires"))
  }
}
