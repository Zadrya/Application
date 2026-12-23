// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:ffi';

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

typedef _PreadNative = IntPtr Function(
  Int fd,
  Pointer<Void> buffer,
  Size count,
  Int64 offset,
);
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

/// Runs [body] while the operating system refuses SQLite's read number
/// [refuse], counted from 1, of any file, once; null refuses none. Returns the
/// result and how many reads there were.
///
/// The real library and the real file are used: only the system call `pread`
/// of SQLite's file layer is replaced, and only on this isolate, so [body]
/// must be synchronous or open the database on it.
Future<(T, int)> withRefusedRead<T>(
  int? refuse,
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
  var reads = 0;
  final replacement = NativeCallable<_PreadNative>.isolateLocal(
    (int fd, Pointer<Void> buffer, int count, int offset) =>
        ++reads == refuse ? -1 : original(fd, buffer, count, offset),
    exceptionalReturn: -1,
  );
  set(vfs, name, replacement.nativeFunction.cast());
  try {
    return (await body(), reads);
  } finally {
    // Null puts SQLite's own call back.
    set(vfs, name, nullptr);
    replacement.close();
    for (final name in names) {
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
