import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/check_page.dart';
import 'pages/config_page.dart';
import 'pages/home_page.dart';
import 'pages/quick_add_page.dart';
import 'sync.dart';

const kAndroidWidgetName = 'OneTaskWidgetProvider';

Future<DavService?> loadService() async {
  final sp = await SharedPreferences.getInstance();
  final user = sp.getString('user');
  final password = sp.getString('password');
  if (user == null || user.isEmpty || password == null || password.isEmpty) {
    return null;
  }
  return DavService(
    url: sp.getString('url') ?? 'https://dav.jianguoyun.com/dav/onetask/tasks.json',
    user: user,
    password: password,
  );
}

/// 每次数据变化后调用：把当前任务文本写给桌面小部件并刷新。
Future<void> refreshWidget(OneTaskDoc? doc) async {
  try {
    await HomeWidget.saveWidgetData<String>('task_text', doc?.current?['text'] as String?);
    await HomeWidget.updateWidget(androidName: kAndroidWidgetName);
  } catch (_) {
    // 小部件刷新失败不影响主流程
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final service = await loadService();
  String initialRoute;
  if (service == null) {
    initialRoute = '/config';
  } else {
    // 桌面小部件冷启动入口：onetask://add / onetask://check
    Uri? uri;
    try {
      uri = await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {}
    switch (uri?.toString()) {
      case 'onetask://add':
        initialRoute = '/quickadd';
        break;
      case 'onetask://check':
        initialRoute = '/check';
        break;
      case 'onetask://cancel':
        initialRoute = '/cancel';
        break;
      default:
        initialRoute = '/';
    }
  }
  runApp(OneTaskApp(initialRoute: initialRoute));
}

class OneTaskApp extends StatelessWidget {
  final String initialRoute;
  const OneTaskApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OneTask',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.teal,
      ),
      initialRoute: initialRoute,
      routes: {
        '/': (_) => const HomePage(),
        '/config': (_) => const ConfigPage(),
        '/quickadd': (_) => const QuickAddPage(),
        '/check': (_) => const CheckPage(),
        '/cancel': (_) => const CheckPage(cancel: true),
      },
    );
  }
}
