import 'package:flutter/material.dart';

import 'ui/controller.dart';
import 'ui/screens.dart';

void main() {
  runApp(const FordLabApp());
}

class FordLabApp extends StatefulWidget {
  const FordLabApp({super.key});

  @override
  State<FordLabApp> createState() => _FordLabAppState();
}

class _FordLabAppState extends State<FordLabApp> {
  final FordLabController _controller = FordLabController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller.loadProfiles();
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      ConnectScreen(controller: _controller),
      ModuleListScreen(controller: _controller),
      LiveDataScreen(controller: _controller),
      LanguageRegionScreen(controller: _controller),
      ConsoleScreen(controller: _controller),
    ];
    return MaterialApp(
      title: 'FORD_LAB',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B1F3A),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: Scaffold(
        appBar: AppBar(
          title: const Text('FORD_LAB'),
          actions: [
            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(
                  _controller.connected ? Icons.link : Icons.link_off,
                  color: _controller.connected ? Colors.green : Colors.grey,
                ),
              ),
            ),
          ],
        ),
        body: IndexedStack(index: _index, children: screens),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.cable), label: 'Connect'),
            NavigationDestination(icon: Icon(Icons.memory), label: 'Modules'),
            NavigationDestination(
              icon: Icon(Icons.show_chart),
              label: 'Live data',
            ),
            NavigationDestination(
              icon: Icon(Icons.language),
              label: 'Language',
            ),
            NavigationDestination(
              icon: Icon(Icons.terminal),
              label: 'UDS console',
            ),
          ],
        ),
      ),
    );
  }
}
