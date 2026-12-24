// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import Foundation

/// A directory could not be excluded from iCloud Backup. `code` is sent to
/// Dart as the `FlutterError` code and must match a `BackupExclusionFailure`
/// name in `lib/core/platform/backup_exclusion.dart`.
struct BackupExclusionError: Error, Equatable {
  enum Code: String {
    case invalidPath, outsideApplicationSupport, createFailed, setFailed, readFailed, notExcluded,
      unexpected
  }

  let code: Code
  let message: String

  /// `error` as its domain and code, plus the underlying POSIX error when
  /// there is one. `localizedDescription` is avoided: it loads localized
  /// strings, which can take seconds on a cold simulator, and its text
  /// depends on the device language.
  static func describe(_ error: Error) -> String {
    let error = error as NSError
    var text = "\(error.domain) \(error.code)"
    if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
      text += " (\(underlying.domain) \(underlying.code))"
    }
    return text
  }
}

/// Keeps directories under `base` out of iCloud Backup by setting
/// `URLResourceValues.isExcludedFromBackup` on them (ADR 0012).
struct BackupExclusion {
  /// Application Support for the channel, always. `SurfaceStore` alone passes
  /// the container of the app group instead (ADR 0057). The tests pass a
  /// temporary stand-in.
  let base: URL
  let fileManager: FileManager

  init(base: URL, fileManager: FileManager = .default) {
    self.base = base.standardizedFileURL
    self.fileManager = fileManager
  }

  /// The app's Application Support directory, created if it is missing.
  static func applicationSupport() throws -> BackupExclusion {
    do {
      let url = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      return BackupExclusion(base: url)
    } catch {
      throw BackupExclusionError(
        code: .createFailed, message: "Application Support: \(BackupExclusionError.describe(error))")
    }
  }

  /// Creates the directory at `path` with any missing parent, excludes it
  /// from backups and checks that the flag reads back. Idempotent.
  @discardableResult
  func ensureExcluded(path: String) throws -> URL {
    var url = try resolve(path)
    var isDirectory: ObjCBool = false
    if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
      guard isDirectory.boolValue else {
        throw BackupExclusionError(code: .createFailed, message: "\(url.path) is not a directory")
      }
    } else {
      do {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
      } catch {
        throw BackupExclusionError(code: .createFailed, message: BackupExclusionError.describe(error))
      }
    }
    // Checked again now that the directory exists, before the flag is set.
    try checkInside(url, path: path)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do {
      try url.setResourceValues(values)
    } catch {
      throw BackupExclusionError(code: .setFailed, message: BackupExclusionError.describe(error))
    }
    guard try readFlag(url) else {
      throw BackupExclusionError(code: .notExcluded, message: "\(url.path) reads back as included")
    }
    return url
  }

  /// Whether the directory at `path` exists and is excluded. Creates nothing.
  func isExcluded(path: String) throws -> Bool {
    let url = try resolve(path)
    guard fileManager.fileExists(atPath: url.path) else { return false }
    return try readFlag(url)
  }

  /// `path` as a URL, only when it is absolute, has no `.` or `..` component
  /// and is the base or inside it.
  private func resolve(_ path: String) throws -> URL {
    let components = path.split(separator: "/", omittingEmptySubsequences: true)
    guard path.hasPrefix("/"), !components.contains("."), !components.contains("..") else {
      throw BackupExclusionError(
        code: .invalidPath, message: "\(path) is not an absolute path without . or ..")
    }
    let url = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    try checkInside(url, path: path)
    return url
  }

  /// Fails unless `url` is physically the base or inside it. Both sides are
  /// compared with their symbolic links resolved, so an alias of the same
  /// directory (`/var` and `/private/var` on iOS) is accepted, and an
  /// existing link that leads out of the base is refused before anything is
  /// created. A dangling link cannot be resolved here: `createDirectory`
  /// refuses it, and `ensureExcluded` checks again before setting the flag.
  private func checkInside(_ url: URL, path: String) throws {
    guard realComponents(url).starts(with: realComponents(base)) else {
      throw BackupExclusionError(
        code: .outsideApplicationSupport, message: "\(path) is outside \(base.path)")
    }
  }

  /// The components of `url` with the symbolic links of its nearest existing
  /// ancestor resolved (`resolvingSymlinksInPath` leaves a path that does not
  /// exist unchanged), followed by the components that do not exist yet.
  private func realComponents(_ url: URL) -> [String] {
    var existing = url
    var missing: [String] = []
    while !fileManager.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
      missing.insert(existing.lastPathComponent, at: 0)
      existing.deleteLastPathComponent()
    }
    return existing.resolvingSymlinksInPath().pathComponents + missing
  }

  /// Reads the flag from a new URL, so no value cached by an earlier call
  /// on another URL instance answers instead of the file system.
  private func readFlag(_ url: URL) throws -> Bool {
    var fresh = URL(fileURLWithPath: url.path, isDirectory: true)
    fresh.removeAllCachedResourceValues()
    do {
      return try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        ?? false
    } catch {
      throw BackupExclusionError(code: .readFailed, message: BackupExclusionError.describe(error))
    }
  }
}

/// The `io.github.zadrya.app/backup` method channel. Methods, each with a
/// `path` argument (an absolute path under Application Support):
/// - `ensureExcluded`: create, exclude and verify; answers `true`;
/// - `isExcluded`: answers whether the directory exists and is excluded.
/// Failures answer a `FlutterError` whose code is a `BackupExclusionError.Code`.
enum BackupExclusionChannel {
  static let name = "io.github.zadrya.app/backup"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      // File system work stays off the main thread; the reply goes back on it.
      DispatchQueue.global(qos: .userInitiated).async {
        let answer = respond(to: call) { try BackupExclusion.applicationSupport() }
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  /// The answer to `call`: a `Bool`, a `FlutterError` or
  /// `FlutterMethodNotImplemented`.
  static func respond(to call: FlutterMethodCall, exclusion: () throws -> BackupExclusion) -> Any {
    guard call.method == "ensureExcluded" || call.method == "isExcluded" else {
      return FlutterMethodNotImplemented
    }
    guard let arguments = call.arguments as? [String: Any], let path = arguments["path"] as? String
    else {
      return FlutterError(
        code: BackupExclusionError.Code.invalidPath.rawValue, message: "missing path argument",
        details: nil)
    }
    do {
      let target = try exclusion()
      if call.method == "ensureExcluded" {
        try target.ensureExcluded(path: path)
        return true
      }
      return try target.isExcluded(path: path)
    } catch let error as BackupExclusionError {
      return FlutterError(code: error.code.rawValue, message: error.message, details: nil)
    } catch {
      return FlutterError(
        code: BackupExclusionError.Code.unexpected.rawValue,
        message: BackupExclusionError.describe(error), details: nil)
    }
  }
}
