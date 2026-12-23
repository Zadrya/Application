// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

// Not exported by package:sqlite3: SQLite's own test hook, which replaces the
// system calls of its file layer in the library the app uses.
const _library = 'package:sqlite3/src/ffi/libsqlite3.g.dart';

@Native<Int Function(Pointer<_Vfs>, Int)>(
  symbol: 'sqlite3_vfs_register',
  assetId: _library,
)
external int _register(Pointer<_Vfs> vfs, int makeDefault);

@Native<Int Function(Pointer<_Vfs>)>(
  symbol: 'sqlite3_vfs_unregister',
  assetId: _library,
)
external int _unregister(Pointer<_Vfs> vfs);

final Pointer<Void> Function(int, int) _allocate = DynamicLibrary.process()
    .lookupFunction<
      Pointer<Void> Function(Size, Size),
      Pointer<Void> Function(int, int)
    >('calloc');

final void Function(Pointer<Void>) _free = DynamicLibrary.process()
    .lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
      'free',
    );

/// Where the C library keeps `errno` for this thread.
final Pointer<Int> Function() _errno = DynamicLibrary.process()
    .lookupFunction<Pointer<Int> Function(), Pointer<Int> Function()>(
      Platform.isMacOS ? '__error' : '__errno_location',
    );

typedef _PreadNative = IntPtr Function(
  Int fd,
  Pointer<Void> buffer,
  Size count,
  Int64 offset,
);
typedef _OpenNative = Int Function(Pointer<Uint8> path, Int flags, Int mode);
typedef _SetSystemCall = Int Function(
  Pointer<_Vfs>,
  Pointer<Uint8>,
  Pointer<Void>,
);
typedef _GetSystemCall = Pointer<Void> Function(Pointer<_Vfs>, Pointer<Uint8>);

/// `sqlite3_vfs`, version 3.
final class _Vfs extends Struct {
  @Int()
  external int version;
  @Int()
  external int fileSize;
  @Int()
  external int maxPath;
  external Pointer<_Vfs> next;
  external Pointer<Uint8> name;
  external Pointer<Void> appData;
  @Array(13)
  external Array<Pointer<Void>> calls;
  external Pointer<NativeFunction<_SetSystemCall>> setSystemCall;
  external Pointer<NativeFunction<_GetSystemCall>> getSystemCall;
  external Pointer<Void> nextSystemCall;
}

/// An error the operating system gives for a refused read.
enum ReadError {
  /// Not permitted.
  eperm(1),

  /// Permission denied.
  eacces(13),

  /// An input or output error of the storage. SQLite reports some of these as
  /// damage: the same code as a page that fails its HMAC.
  eio(5);

  new(this.errno);

  /// Its number, the same on Linux and macOS.
  final int errno;
}

/// Which of SQLite's reads the operating system refuses, counted from 1, and
/// how many there were.
final class RefusedReads {
  /// Refuses none, and only counts.
  new none({this.suffix = ''})
    : first = 0,
      error = ReadError.eio,
      last = 0,
      page = null;

  /// Refuses only read number [first].
  new once(this.first, this.error, {this.suffix = ''})
    : last = first,
      page = null;

  /// Refuses read number [first] and every later one.
  new from(this.first, this.error, {this.suffix = ''})
    : last = null,
      page = null;

  /// Refuses every read of page [page] of the database, counted from 1, as a
  /// bad sector does.
  new ofPage(int this.page, this.error)
    : first = 1,
      last = null,
      suffix = '.db';

  /// The first read that is refused.
  final int first;

  /// The last one, or null for no end.
  final int? last;

  /// The page whose reads are refused, or null for any.
  final int? page;

  /// How the paths end of the files whose reads are refused and counted:
  /// empty for every file, `-journal` for the rollback journal.
  final String suffix;

  /// What the refused reads fail with.
  final ReadError error;

  /// How many reads there were.
  int count = 0;

  /// Whether a read now of the whole file at [path] would be refused, by
  /// SQLite or not.
  bool refusesWholeFile(String path) {
    if (!path.endsWith(suffix)) return false;
    final last = this.last;
    return count + 1 >= first && (last == null || count + 1 <= last);
  }

  bool _refuses(String path, int offset, int bytes) {
    if (!path.endsWith(suffix)) return false;
    final page = this.page;
    final refused = page == null
        ? refusesWholeFile(path)
        : _touches(page, offset, bytes);
    count++;
    return refused;
  }

  static bool _touches(int page, int offset, int bytes) {
    return offset < page * 4096 && offset + bytes > (page - 1) * 4096;
  }

  @override
  String toString() => page != null
      ? '${error.name}, page $page'
      : '${error.name}, read $first${suffix.isEmpty ? '' : ' of $suffix'}'
            '${last == null ? ' and later' : ''}';
}

/// Runs [body] while the operating system refuses SQLite's reads of any file
/// as [refused] says, with its errno.
///
/// The real library and the real file are used: only the system call `pread`
/// of SQLite's file layer is replaced, and `open`, to know which file is read,
/// and only on this isolate, so [body] must open the database on it.
Future<T> withRefusedReads<T>(
  RefusedReads refused,
  Future<T> Function() body,
) async {
  final vfs = _unixVfs();
  final set = vfs.ref.setSystemCall
      .asFunction<int Function(Pointer<_Vfs>, Pointer<Uint8>, Pointer<Void>)>();
  final get = vfs.ref.getSystemCall
      .asFunction<Pointer<Void> Function(Pointer<_Vfs>, Pointer<Uint8>)>();

  // The library uses one of the two, depending on how it was built.
  final names = [_nativeString('pread'), _nativeString('pread64')];
  final name = names.firstWhere(
    (name) => get(vfs, name) != nullptr,
    orElse: () => throw StateError('SQLite does not read with pread'),
  );
  final original = get(vfs, name)
      .cast<NativeFunction<_PreadNative>>()
      .asFunction<int Function(int, Pointer<Void>, int, int)>();
  final openName = _nativeString('open');
  final originalOpen = get(vfs, openName)
      .cast<NativeFunction<_OpenNative>>()
      .asFunction<int Function(Pointer<Uint8>, int, int)>();
  final paths = <int, String>{};
  final opens = NativeCallable<_OpenNative>.isolateLocal((
    Pointer<Uint8> path,
    int flags,
    int mode,
  ) {
    final fd = originalOpen(path, flags, mode);
    if (fd >= 0) paths[fd] = _dartString(path);
    return fd;
  }, exceptionalReturn: -1);
  final replacement = NativeCallable<_PreadNative>.isolateLocal((
    int fd,
    Pointer<Void> buffer,
    int count,
    int offset,
  ) {
    final refuses = refused._refuses(paths[fd] ?? '', offset, count);
    if (!refuses) return original(fd, buffer, count, offset);
    _errno().value = refused.error.errno;
    return -1;
  }, exceptionalReturn: -1);
  set(vfs, openName, opens.nativeFunction.cast());
  set(vfs, name, replacement.nativeFunction.cast());
  try {
    return await body();
  } finally {
    // Null puts SQLite's own call back.
    set(vfs, name, nullptr);
    set(vfs, openName, nullptr);
    replacement.close();
    opens.close();
    for (final name in [...names, openName]) {
      _free(name.cast());
    }
  }
}

/// SQLite's own file layer, below the one that encrypts. The library does not
/// export `sqlite3_vfs_find`, so a file layer of ours is put at the head of
/// SQLite's list for a moment, and the list is read from there.
Pointer<_Vfs> _unixVfs() {
  final head = _allocate(1, sizeOf<_Vfs>()).cast<_Vfs>();
  final name = _nativeString('zadrya-test');
  head.ref
    ..version = 1
    ..name = name;
  _register(head, 1);
  try {
    for (var vfs = head.ref.next; vfs != nullptr; vfs = vfs.ref.next) {
      if (_dartString(vfs.ref.name) == 'unix' && vfs.ref.version >= 3) {
        return vfs;
      }
    }
    throw StateError('SQLite has no unix file layer to replace');
  } finally {
    _unregister(head);
    _free(name.cast());
    _free(head.cast());
  }
}

String _dartString(Pointer<Uint8> text) {
  var length = 0;
  while (text[length] != 0) {
    length++;
  }
  return ascii.decode(text.asTypedList(length));
}

Pointer<Uint8> _nativeString(String text) {
  final bytes = [...ascii.encode(text), 0];
  final pointer = _allocate(bytes.length, 1).cast<Uint8>();
  pointer.asTypedList(bytes.length).setAll(0, bytes);
  return pointer;
}
