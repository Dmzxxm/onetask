import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../sync.dart';

/// 桌面小部件「✓ / ✕」点进来的一次性处理页：同步完成后自动退回桌面。
class CheckPage extends StatefulWidget {
  const CheckPage({super.key, this.cancel = false});

  final bool cancel;

  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  String _status = '处理中…';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final dav = await loadService();
      if (dav == null) {
        setState(() => _status = '尚未配置，请先打开应用完成设置');
        return;
      }
      final doc = await dav.ensure();
      if (!doc.hasCurrent) {
        setState(() => _status = '当前没有待完成任务');
      } else if (widget.cancel) {
        cancelTask(doc);
        await dav.put(doc);
        await refreshWidget(doc);
        setState(() => _status = '已取消 ✕');
      } else {
        finishTask(doc);
        await dav.put(doc);
        await refreshWidget(doc);
        setState(() => _status = '已完成 ✓');
      }
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) await SystemNavigator.pop();
    } catch (e) {
      setState(() => _status = '失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black54,
      body: Center(
        child: Card(
          color: const Color(0xFF2B2B2F),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
            child: Text(_status, style: const TextStyle(fontSize: 16)),
          ),
        ),
      ),
    );
  }
}
