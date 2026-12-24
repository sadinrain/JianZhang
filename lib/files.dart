import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'models.dart';

const maxBackup = 20 * 1024 * 1024;
final _random = Random.secure();
List<int> _randomBytes(int n) => List.generate(n, (_) => _random.nextInt(256));
final _kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 210000, bits: 256);
Future<SecretKey> _key(String password, List<int> salt) =>
    _kdf.deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
Future<String> pinHash(String pin) async {
  final salt = _randomBytes(16);
  final key = await _key(pin, salt);
  return '${base64Encode(salt)}:${base64Encode(await key.extractBytes())}';
}

Future<bool> verifyPin(String pin, String stored) async {
  final parts = stored.split(':');
  if (parts.length != 2) return false;
  final expected = base64Decode(parts[1]),
      actual = await (await _key(pin, base64Decode(parts[0]))).extractBytes();
  if (expected.length != actual.length) return false;
  int diff = 0;
  for (int i = 0; i < actual.length; i++) {
    diff |= actual[i] ^ expected[i];
  }
  return diff == 0;
}

void validateBackupPassword(String password) {
  if (password.length < 8 || password.trim().isEmpty) {
    throw const FormatException('备份密码至少 8 位，且不能全为空白');
  }
}

Future<Uint8List> encodeBackup(
  Map<String, dynamic> data, {
  String? password,
}) async {
  final raw = utf8.encode(jsonEncode(data));
  if (raw.length > maxBackup) throw const FormatException('备份超过 20 MB 限制');
  if (password == null) return Uint8List.fromList(raw);
  validateBackupPassword(password);
  final salt = _randomBytes(16), nonce = _randomBytes(12);
  final box = await AesGcm.with256bits().encrypt(
    raw,
    secretKey: await _key(password, salt),
    nonce: nonce,
  );
  final envelope = {
    'encrypted': true,
    'version': 1,
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce),
    'ciphertext': base64Encode(box.cipherText),
    'mac': base64Encode(box.mac.bytes),
  };
  final result = Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  if (result.length > maxBackup) throw const FormatException('加密备份超过 20 MB 限制');
  return result;
}

bool isEncryptedBackup(Uint8List bytes) {
  if (bytes.length > maxBackup) throw const FormatException('文件太大');
  final j = jsonDecode(utf8.decode(bytes));
  return j is Map && j['encrypted'] == true;
}

Future<Map<String, dynamic>> decodeBackup(
  Uint8List bytes, {
  String? password,
}) async {
  if (bytes.length > maxBackup) throw const FormatException('备份文件太大');
  final obj = jsonDecode(utf8.decode(bytes));
  if (obj is! Map) throw const FormatException('备份格式无效');
  if (obj['encrypted'] == true) {
    if (obj['version'] != 1 || password == null || password.isEmpty)
      throw const FormatException('需要正确的备份密码');
    try {
      final box = SecretBox(
        base64Decode(obj['ciphertext'] as String),
        nonce: base64Decode(obj['nonce'] as String),
        mac: Mac(base64Decode(obj['mac'] as String)),
      );
      final raw = await AesGcm.with256bits().decrypt(
        box,
        secretKey: await _key(password, base64Decode(obj['salt'] as String)),
      );
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(raw)) as Map);
    } catch (_) {
      throw const FormatException('密码不正确或备份文件已损坏');
    }
  }
  return Map<String, dynamic>.from(obj);
}

List<List<String>> billRows(
  List<Entry> entries,
  Map<String, String> accounts,
  Map<String, String> categories, {
  bool anonymous = false,
}) {
  return [
    [
      '日期',
      '类型',
      '分类',
      '金额（元）',
      '币种',
      if (!anonymous) ...['账户', '转入账户', '备注'],
    ],
    ...entries
        .where((e) => e.type != 'opening')
        .map(
          (e) => [
            e.date,
            txnTypes[e.type] ?? e.type,
            categories[e.categoryId] ?? (e.type == 'transfer' ? '转账' : ''),
            plainMoney(e.cents),
            'CNY',
            if (!anonymous) ...[
              accounts[e.accountId] ?? '',
              accounts[e.targetId] ?? '',
              e.note,
            ],
          ],
        ),
  ];
}

String csvCell(String s) {
  final unsafe =
      RegExp(r'^[\s\uFEFF]*[=+\-@]').hasMatch(s) ||
      RegExp(r'^[\t\r\n]').hasMatch(s);
  return '"${(unsafe ? "'$s" : s).replaceAll('"', '""')}"';
}

Uint8List csvBytes(List<List<String>> rows) => Uint8List.fromList(
  utf8.encode(
    '\uFEFF${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}\r\n',
  ),
);
String _xml(String s) => s
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
Uint8List xlsxBytes(List<List<String>> rows) {
  final archive = Archive();
  void add(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  add(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>',
  );
  add(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="账单" sheetId="1" r:id="rId1"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
  );
  final sheet = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><cols><col min="1" max="3" width="16" customWidth="1"/><col min="4" max="7" width="14" customWidth="1"/><col min="8" max="8" width="30" customWidth="1"/></cols><sheetData>',
  );
  for (final row in rows.indexed) {
    final rn = row.$1 + 1;
    sheet.write('<row r="$rn">');
    for (final col in row.$2.indexed) {
      final cell = '${String.fromCharCode(65 + col.$1)}$rn';
      if (rn > 1 && col.$1 == 3 && RegExp(r'^-?\d+\.\d{2}$').hasMatch(col.$2)) {
        sheet.write('<c r="$cell"><v>${col.$2}</v></c>');
      } else {
        sheet.write(
          '<c r="$cell" t="inlineStr"><is><t xml:space="preserve">${_xml(col.$2)}</t></is></c>',
        );
      }
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData></worksheet>');
  add('xl/worksheets/sheet1.xml', sheet.toString());
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class LocalFiles {
  static const _channel = MethodChannel('com.jianzhang.ledger/files');
  static Future<bool> save(String name, String mime, Uint8List bytes) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': name,
        'mime': mime,
        'bytes': bytes,
      }) ??
      false;
  static Future<Uint8List?> open() async =>
      _channel.invokeMethod<Uint8List>('open');
}
