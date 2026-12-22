import 'dart:convert';

import 'package:http/http.dart' as http;

/// 与 Windows 端共享的同一份数据文档结构。
class OneTaskDoc {
  Map<String, dynamic>? current;
  List<Map<String, dynamic>> done = [];

  OneTaskDoc({this.current, List<Map<String, dynamic>>? done})
      : done = done ?? [];

  static OneTaskDoc empty() => OneTaskDoc();

  static OneTaskDoc fromJson(Map<String, dynamic> m) {
    return OneTaskDoc(
      current: m['current'] is Map<String, dynamic> ? m['current'] : null,
      done: (m['done'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {'version': 1, 'current': current, 'done': done};

  bool get hasCurrent => current != null;
}

/// 极简 WebDAV 客户端，覆盖坚果云所需的 GET/PUT/MKCOL。
class DavService {
  final String url;
  final String user;
  final String password;

  DavService({required String url, required this.user, required this.password})
      : url = url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  Map<String, String> get _headers => {
        'Authorization':
            'Basic ${base64.encode(utf8.encode('$user:$password'))}',
        'Content-Type': 'application/json; charset=utf-8',
      };

  /// 返回 null 表示远端尚无文件；其余异常抛出。
  Future<OneTaskDoc?> get() async {
    final resp = await http.get(Uri.parse(url), headers: _headers);
    if (resp.statusCode == 404) return null;
    if (resp.statusCode != 200) {
      throw Exception('GET ${resp.statusCode}');
    }
    final raw = utf8.decode(resp.bodyBytes);
    // 兼容 Windows 端写入的 UTF-8 BOM
    final stripped = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
    final docJson = json.decode(stripped);
    if (docJson is! Map || !docJson.containsKey('current')) {
      return OneTaskDoc.empty();
    }
    return OneTaskDoc.fromJson(Map<String, dynamic>.from(docJson));
  }

  Future<void> put(OneTaskDoc doc) async {
    // 与 Windows 端格式一致：缩进换行 + UTF-8 BOM
    const encoder = JsonEncoder.withIndent('  ');
    final body = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(encoder.convert(doc.toJson()))];
    final resp = await http.put(
      Uri.parse(url),
      headers: _headers,
      body: body,
    );
    if (resp.statusCode >= 300) {
      throw Exception('PUT ${resp.statusCode}');
    }
  }

  Future<OneTaskDoc> ensure() async {
    final doc = await get();
    if (doc != null) return doc;
    // 远端无文件：尝试逐级创建目录后写入初始文档
    final dir = url.contains('/') ? url.substring(0, url.lastIndexOf('/')) : url;
    try {
      await http.Client()
          .send(http.Request('MKCOL', Uri.parse(dir))..headers.addAll(_headers));
    } catch (_) {/* 目录已存在等情况忽略 */}
    final empty = OneTaskDoc.empty();
    await put(empty);
    return empty;
  }
}

/// 完成当前任务：移入 done 存档并清空 current。
void finishTask(OneTaskDoc doc, {DateTime? now}) {
  final cur = doc.current;
  if (cur == null) return;
  cur['finished'] = _fmt(now ?? DateTime.now());
  cur['result'] = 'done';
  _archive(doc, cur);
}

/// 取消当前任务（放弃执行）：移入 done 存档并标记 result=cancelled。
void cancelTask(OneTaskDoc doc, {DateTime? now}) {
  final cur = doc.current;
  if (cur == null) return;
  cur['finished'] = _fmt(now ?? DateTime.now());
  cur['result'] = 'cancelled';
  _archive(doc, cur);
}

String _fmt(DateTime t) =>
    t.toLocal().toString().substring(0, 16).replaceAll('T', ' ');

void _archive(OneTaskDoc doc, Map<String, dynamic> cur) {
  doc.done.add(cur);
  if (doc.done.length > 200) doc.done = doc.done.sublist(doc.done.length - 200);
  doc.current = null;
}

/// 新建任务：仅在无当前任务时允许。
bool createTask(OneTaskDoc doc, String text, {DateTime? now}) {
  if (doc.hasCurrent || text.trim().isEmpty) return false;
  doc.current = {
    'text': text.trim(),
    'created': (now ?? DateTime.now())
        .toLocal()
        .toString()
        .substring(0, 16)
        .replaceAll('T', ' '),
  };
  return true;
}
