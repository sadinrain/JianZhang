import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:sqlite3/sqlite3.dart';
import 'schema.dart';

const _channel = MethodChannel('com.jianzhang.ledger/storage');
const _tables = [
  'books',
  'accounts',
  'categories',
  'entries',
  'postings',
  'budgets',
  'prefs',
];
const _header = 'SQLite format 3\u0000';

bool _plain(File file) {
  final handle = file.openSync();
  try {
    final bytes = handle.readSync(16);
    if (bytes.length != 16) throw StateError('数据库文件不完整');
    return latin1.decode(bytes) == _header;
  } finally {
    handle.closeSync();
  }
}

Future<Uint8List> deviceKey(File file) async {
  final create = !file.existsSync() || _plain(file);
  final key = await _channel.invokeMethod<Uint8List>('databaseKey', create);
  if (key == null || key.length != 32) throw StateError('本机密钥不可用');
  return key;
}

Future<DatabaseSetup> prepareStorage(File file, Uint8List key) async {
  if (key.length != 32) throw ArgumentError('密钥长度无效');
  final hex = key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  if (file.existsSync() && _plain(file)) {
    await Isolate.run(() => _migrate(file, hex));
  } else if (!file.existsSync() &&
      File('${file.path}.encrypting').existsSync()) {
    throw StateError('找不到原账本，请保留迁移文件');
  }
  return (db) => _unlock(db, hex);
}

void _unlock(Database db, String hex) {
  try {
    db.execute("PRAGMA cipher = 'chacha20'");
    if (db.select('PRAGMA cipher').single.values.single != 'chacha20') {
      throw StateError('加密组件不可用');
    }
    db.execute("PRAGMA hexkey = '$hex'");
    db.execute('PRAGMA temp_store = MEMORY');
    db.select('SELECT count(*) FROM sqlite_master');
  } catch (_) {
    // Do not forward driver errors containing key pragmas.
    throw StateError('无法解锁本机账本');
  }
}

void _check(Database db) {
  if (db.userVersion != 1 ||
      db.select('PRAGMA integrity_check').single.values.single != 'ok' ||
      db.select('PRAGMA foreign_key_check').isNotEmpty) {
    throw StateError('账本完整性检查失败');
  }
}

void _compare(Database db) {
  // Compare in both directions, including implicit rowids used for ordering.
  for (final table in ['sqlite_master', ..._tables]) {
    final fields = table == 'sqlite_master'
        ? 'type,name,tbl_name,sql'
        : 'rowid,*';
    final filter = table == 'sqlite_master'
        ? " WHERE name NOT GLOB 'sqlite_stat*'"
        : '';
    final now = 'SELECT $fields FROM main.$table$filter';
    final old = 'SELECT $fields FROM legacy.$table$filter';
    if (db.select('$now EXCEPT $old LIMIT 1').isNotEmpty ||
        db.select('$old EXCEPT $now LIMIT 1').isNotEmpty) {
      throw StateError('加密副本校验失败');
    }
  }
}

void _migrate(File file, String hex) {
  final tmp = File('${file.path}.encrypting');
  final source = sqlite3.open(file.path, mode: OpenMode.readWrite);
  try {
    source.execute('PRAGMA temp_store = MEMORY');
    // Recover hot journals and fold any committed WAL pages into the source.
    _check(source);
    if (source.select('PRAGMA journal_mode=DELETE').single.values.single !=
        'delete') {
      throw StateError('账本正在使用');
    }
  } finally {
    source.close();
  }
  const suffixes = ['-wal', '-shm', '-journal'];
  void removeStage() {
    for (final suffix in [...suffixes, '']) {
      final f = File('${tmp.path}$suffix');
      if (f.existsSync()) f.deleteSync();
    }
  }

  removeStage();
  try {
    final copy = sqlite3.open(tmp.path);
    try {
      _unlock(copy, hex);
      copy.execute('PRAGMA synchronous=FULL');
      copy.execute("ATTACH DATABASE ? AS legacy KEY ''", [file.path]);
      copy.execute('BEGIN IMMEDIATE');
      for (final sql in schemaV1) {
        copy.execute(sql);
      }
      for (final table in _tables) {
        final columns = copy
            .select('PRAGMA main.table_info($table)')
            .map((row) => row['name'])
            .join(',');
        copy.execute(
          'INSERT INTO main.$table(rowid,$columns) '
          'SELECT rowid,* FROM legacy.$table',
        );
      }
      copy.userVersion = 1;
      copy.execute('COMMIT');
    } finally {
      copy.close();
    }
    if (_plain(tmp)) throw StateError('未能加密账本');
    final verify = sqlite3.open(tmp.path, mode: OpenMode.readOnly);
    try {
      _unlock(verify, hex);
      _check(verify);
      verify.execute("ATTACH DATABASE ? AS legacy KEY ''", [file.path]);
      _compare(verify);
    } finally {
      verify.close();
    }
    for (final path in [file.path, tmp.path]) {
      if (suffixes.any((s) => File('$path$s').existsSync())) {
        throw StateError('存在未合并的数据库日志');
      }
    }
    // Android rename(2) replaces the old file atomically on the same volume.
    tmp.renameSync(file.path);
  } finally {
    removeStage();
  }
}
