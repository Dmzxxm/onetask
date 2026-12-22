import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../sync.dart';

/// 桌面小部件「+ 新任务」点进来的快速输入浮层。
class QuickAddPage extends StatefulWidget {
  const QuickAddPage({super.key});

  @override
  State<QuickAddPage> createState() => _QuickAddPageState();
}

class _QuickAddPageState extends State<QuickAddPage> {
  final _input = TextEditingController();
  String _status = '';
  bool _busy = false;

  Future<void> _save() async {
    final text = _input.text.trim();
    if (text.isEmpty) {
      setState(() => _status = '任务内容为空');
      return;
    }
    setState(() {
      _busy = true;
      _status = '保存中…';
    });
    try {
      final dav = await loadService();
      if (dav == null) {
        setState(() => _status = '尚未配置，请先打开应用完成设置');
        return;
      }
      final doc = await dav.ensure();
      if (doc.hasCurrent) {
        setState(() => _status = '已有未完成任务：${doc.current!['text']}');
        return;
      }
      createTask(doc, text);
      await dav.put(doc);
      await refreshWidget(doc);
      if (!mounted) return;
      await SystemNavigator.pop(); // 保存成功后回到桌面
    } catch (e) {
      setState(() => _status = '失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 半透明遮罩背景，视觉上即「桌面上的快速输入框」
      backgroundColor: Colors.black54,
      body: GestureDetector(
        onTap: () => SystemNavigator.pop(),
        child: Center(
          child: GestureDetector(
            onTap: () {}, // 阻断冒泡，点卡片本身不关闭
            child: Card(
              color: const Color(0xFF2B2B2F),
              margin: const EdgeInsets.symmetric(horizontal: 24),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _input,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: '新任务，回车保存',
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _busy ? null : _save(),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : () => SystemNavigator.pop(),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: _busy ? null : _save,
                          child: const Text('保存'),
                        ),
                      ],
                    ),
                    if (_status.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(_status,
                            style: const TextStyle(color: Colors.amber, fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
