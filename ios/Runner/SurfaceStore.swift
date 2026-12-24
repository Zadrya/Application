// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import Foundation
import WidgetKit

/// The surface content could not be written, protected or deleted. `code` is
/// sent to Dart as the `FlutterError` code and must match a
/// `SurfaceStoreFailure` name in lib/features/surfaces/data/surface_store.dart.
/// It says nothing else: neither the content nor the system's own error.
struct SurfaceStoreError: Error, Equatable {
  enum Code: String {
    case noContainer, notExcluded, writeFailed, deleteFailed
  }

  let code: Code
}

/// Writes and deletes the one file the app shares with its widget extension
/// (docs/adr/0057-ios-widget-extension.md). `SurfaceFile` says where it is and
/// reads it.
struct SurfaceStore {
  /// The container of the app group, or a temporary stand-in in the tests. Nil
  /// when this build does not have the app group.
  let container: URL?
  var fileManager = FileManager.default
  /// Asks the system to draw the widgets again.
  var reload: () -> Void = { WidgetCenter.shared.reloadAllTimelines() }

  /// Replaces the file. A failure leaves none, neither the new content nor the
  /// one before it, which may have a name that is hidden by now; only
  /// `deleteFailed` says that something may be left.
  func write(_ bytes: Data) throws {
    guard let container else { throw SurfaceStoreError(code: .noContainer) }
    do {
      try exclude(in: container)
      try replace(SurfaceFile.url(in: container), with: bytes)
    } catch {
      try delete()
      throw error
    }
    reload()
  }

  /// Excludes the directory from backups again, if there is one: a restore or
  /// an update of the system could clear the flag (ADR 0012). One that cannot
  /// be excluded is deleted. Without a container it is `noContainer`.
  func protect() throws {
    guard let container else { throw SurfaceStoreError(code: .noContainer) }
    guard fileManager.fileExists(atPath: SurfaceFile.directory(in: container).path) else { return }
    do { try exclude(in: container) } catch { try delete() }
  }

  /// Deletes the directory with everything in it. Without a container it is
  /// `noContainer`, never "deleted": an earlier file may still be there, and
  /// only the Dart side knows whether one was written. The widgets are always
  /// drawn again: a wipe that was killed after the file was gone may not have
  /// asked for it.
  func delete() throws {
    defer { reload() }
    guard let container else { throw SurfaceStoreError(code: .noContainer) }
    do {
      try fileManager.removeItem(at: SurfaceFile.directory(in: container))
    } catch CocoaError.fileNoSuchFile {
      // Already gone.
    } catch {
      throw SurfaceStoreError(code: .deleteFailed)
    }
  }

  /// Creates the directory if it is missing. The base is the container, and
  /// only here: the channel of `BackupExclusion` still refuses it.
  private func exclude(in container: URL) throws {
    do {
      try BackupExclusion(base: container, fileManager: fileManager)
        .ensureExcluded(path: SurfaceFile.directory(in: container).path)
    } catch {
      throw SurfaceStoreError(code: .notExcluded)
    }
  }

  /// Writes a file next to `url` and renames it over. Its name is always the
  /// same, so one that a killed app left is replaced, and never a second copy.
  ///
  /// A widget is drawn while the phone is locked, so the protection is the
  /// strictest that still lets the file be read then: from the first unlock
  /// after a restart on. The system keeps it over the rename.
  private func replace(_ url: URL, with bytes: Data) throws {
    let new = url.appendingPathExtension("new")
    try? fileManager.removeItem(at: new)
    do {
      try bytes.write(
        to: new, options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
    } catch {
      throw SurfaceStoreError(code: .writeFailed)
    }
    guard rename(new.path, url.path) == 0 else { throw SurfaceStoreError(code: .writeFailed) }
  }
}

/// The `io.github.zadrya.app/surfaces` method channel:
/// - `write`, with the bytes of the file; `protect`; `delete`: each answers
///   `true`, or a `FlutterError` whose code is a `SurfaceStoreError.Code`;
/// - `widgets`: answers a `WidgetPresence` name of the Dart side.
enum SurfaceStoreChannel {
  static let name = "io.github.zadrya.app/surfaces"

  /// One call at a time, in order, so that no write ends after a later delete.
  private static let queue = DispatchQueue(label: name, qos: .userInitiated)

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      if call.method == "widgets" {
        WidgetCenter.shared.getCurrentConfigurations { widgets in
          let answer = presence(ofKinds: widgets.map { $0.map(\.kind) })
          DispatchQueue.main.async { result(answer) }
        }
        return
      }
      queue.async {
        let answer = respond(to: call, store: SurfaceStore(container: SurfaceFile.container()))
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  /// Whether the user has a widget that shows the content, given the kind of
  /// every widget of the app that is on a screen. An error is no answer: it
  /// must not read as "none".
  static func presence(ofKinds kinds: Result<[String], Error>) -> String {
    switch kinds {
    case .success(let kinds): return kinds.contains(SurfaceWidget.kind) ? "installed" : "none"
    case .failure: return "unknown"
    }
  }

  /// The answer to `call`: `true`, a `FlutterError` or
  /// `FlutterMethodNotImplemented`.
  static func respond(to call: FlutterMethodCall, store: SurfaceStore) -> Any {
    do {
      switch (call.method, call.arguments) {
      case ("write", let bytes as FlutterStandardTypedData): try store.write(bytes.data)
      case ("protect", _): try store.protect()
      case ("delete", _): try store.delete()
      default: return FlutterMethodNotImplemented
      }
      return true
    } catch {
      let code = (error as? SurfaceStoreError)?.code ?? .writeFailed
      return FlutterError(code: code.rawValue, message: nil, details: nil)
    }
  }
}
