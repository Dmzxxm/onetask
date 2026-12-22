import 'dart:async';

import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

import '../main.dart';
import '../sync.dart' show DavService, OneTaskDoc, cancelTask, createTask, finishTask;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  DavService? _dav;
  OneTaskDoc _doc = OneTaskDoc.empty();
  final _input = TextEditingController();
  String _status = '';
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
    // 与电脑端一致：20 秒轮询远端变化
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!_busy) _refresh();
    });
    // 小部件热启动（应用在后台时点击小部件按钮）；流元素为 Uri?
    try {
      HomeWidget.widgetClicked.listen((uri) {
        switch (uri?.toString()) {
          case 'onetask://add':
            Navigator.of(context).pushNamed('/quickadd');
            break;
          case 'onetask://check':
            Navigator.of(context).pushNamed('/check');
            break;
          case 'onetask://cancel':
            Navigator.of(context).pushNamed('/cancel');
            break;
        }
      });
    } catch (_) {}
  }

  // 从后台切回前台时立即刷新一次
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _init() async {
    _dav = await loadService();
    if (_dav == null && mounted) {
      Navigator.of(context).pushReplacementNamed('/config');
      return;
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    if (_dav == null) return;
    setState(() => _busy = true);
    try {
      final doc = await _dav!.ensure();
      if (!mounted) return;
      setState(() {
        _doc = doc;
        _status = '';
      });
      await refreshWidget(doc);
    } catch (e) {
      if (mounted) setState(() => _status = '同步失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    if (!_doc.hasCurrent && !createTask(_doc, _input.text)) {
      setState(() => _status = '请输入任务内容');
      return;
    }
    setState(() => _busy = true);
    try {
      await _dav!.put(_doc);
      if (!mounted) return;
      _input.clear();
      setState(() => _status = '');
      await refreshWidget(_doc);
    } catch (e) {
      if (mounted) setState(() => _status = '上传失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    setState(() => _busy = true);
    try {
      finishTask(_doc);
      await _dav!.put(_doc);
      if (!mounted) return;
      setState(() => _status = '');
      await refreshWidget(_doc);
    } catch (e) {
      if (mounted) setState(() => _status = '上传失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    setState(() => _busy = true);
    try {
      cancelTask(_doc);
      await _dav!.put(_doc);
      if (!mounted) return;
      setState(() => _status = '');
      await refreshWidget(_doc);
    } catch (e) {
      setState(() => _status = '上传失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF202124),
      appBar: AppBar(
        title: const Text('OneTask'),
        actions: [
          IconButton(icon: const Icon(Icons.settings), onPressed: () {
            Navigator.of(context).pushNamed('/config');
          }),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_doc.hasCurrent) ..._buildCurrent() else ..._buildEmpty(),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_status, style: const TextStyle(color: Colors.amber)),
              ),
            const SizedBox(height: 16),
            Expanded(child: _buildArchive()),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildCurrent() {
    final cur = _doc.current!;
    return [
      Card(
        color: const Color(0xFF2B2B2F),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cur['text'] ?? '',
                  style: const TextStyle(fontSize: 18, height: 1.4)),
              if (cur['created'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('创建于 ${cur['created']}',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 与电脑端浮窗一致：仅显示 ✓ 与 ✕ 图标
                  IconButton.filled(
                    onPressed: _busy ? null : _finish,
                    icon: const Icon(Icons.check, color: Colors.white, size: 28),
                    style: IconButton.styleFrom(backgroundColor: Colors.green),
                  ),
                  const SizedBox(width: 20),
                  IconButton.filled(
                    onPressed: _busy ? null : _cancel,
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    style: IconButton.styleFrom(backgroundColor: Colors.redAccent),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildEmpty() {
    return [
      Card(
        color: const Color(0xFF2B2B2F),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  autofocus: false,
                  decoration: const InputDecoration(
                    hintText: '输入新任务，回车创建',
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _busy ? null : _create(),
                ),
              ),
              IconButton.filled(
                onPressed: _busy ? null : _create,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildArchive() {
    final done = _doc.done.reversed.toList();
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF26282B),
        borderRadius: BorderRadius.circular(12),
      ),
      child: done.isEmpty
          ? const Center(
              child: Text('暂无完成记录', style: TextStyle(color: Colors.grey)))
          : ListView.separated(
              padding: const EdgeInsets.all(8),
              itemCount: done.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final t = done[i];
                final cancelled = t['result'] == 'cancelled';
                return ListTile(
                  dense: true,
                  leading: cancelled
                      ? const Icon(Icons.close, color: Colors.redAccent, size: 18)
                      : const Icon(Icons.check, color: Colors.green, size: 18),
                  title: Text(t['text'] ?? '',
                      style: TextStyle(
                          fontSize: 14,
                          color: cancelled ? Colors.grey.shade600 : Colors.grey,
                          decoration: cancelled
                              ? TextDecoration.lineThrough
                              : TextDecoration.none)),
                  subtitle: t['finished'] != null
                      ? Text('完成于 ${t['finished']}',
                          style: const TextStyle(fontSize: 11))
                      : null,
                );
              },
            ),
    );
  }
}
