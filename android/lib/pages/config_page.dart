import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../sync.dart';

class ConfigPage extends StatefulWidget {
  const ConfigPage({super.key});

  @override
  State<ConfigPage> createState() => _ConfigPageState();
}

class _ConfigPageState extends State<ConfigPage> {
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  String _status = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    setState(() {
      _url.text = sp.getString('url') ??
          'https://dav.jianguoyun.com/dav/onetask/tasks.json';
      _user.text = sp.getString('user') ?? '';
      _password.text = sp.getString('password') ?? '';
    });
  }

  Future<void> _save() async {
    final user = _user.text.trim();
    final password = _password.text.trim();
    if (user.isEmpty || password.isEmpty) {
      setState(() => _status = '请填写账号与应用密码');
      return;
    }
    setState(() {
      _busy = true;
      _status = '连接中…';
    });
    try {
      final dav = DavService(url: _url.text.trim(), user: user, password: password);
      await dav.ensure();
      final sp = await SharedPreferences.getInstance();
      await sp.setString('url', _url.text.trim());
      await sp.setString('user', user);
      await sp.setString('password', password);
      if (!mounted) return;
      setState(() => _status = '已连接 ✓');
      Navigator.of(context).pushReplacementNamed('/');
    } catch (e) {
      setState(() => _status = '连接失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF202124),
      appBar: AppBar(title: const Text('坚果云 WebDAV 设置')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _url,
              decoration: const InputDecoration(labelText: 'WebDAV 地址'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _user,
              decoration: const InputDecoration(labelText: '账号（邮箱）'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: '应用密码（坚果云安全选项生成）'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('保存并连接'),
            ),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_status, style: const TextStyle(color: Colors.amber)),
              ),
          ],
        ),
      ),
    );
  }
}
