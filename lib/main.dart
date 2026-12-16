import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'ble.dart';
import 'favorites.dart';
import 'pages.dart';
import 'updates.dart';

const teal = Color(0xFF4DD4D4);
const orange = Color(0xFFFFAA00);
const green = Color(0xFF5AB45A);
const red = Color(0xFFFF4444);
const bg = Color(0xFF060E0E);
const card = Color(0xFF0E1D1D);
const modeColors = [green, teal, red];

final ble = Ble();
final updates = Updates();
final favorites = Favorites();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_ES');
  await favorites.load();
  ble.favNames = () => favorites.names;
  ble.onCall = favorites.call;
  favorites.addListener(ble.sendFavs);
  runApp(const VescApp());
  ble.start();
  updates.check();
}

class VescApp extends StatelessWidget {
  const VescApp({super.key});
  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.dark, surface: bg)
        .copyWith(primary: teal, secondary: orange, error: red);
    return MaterialApp(
      title: 'VESC Display',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        useMaterial3: true,
        cardTheme: const CardThemeData(color: card, margin: EdgeInsets.zero),
        appBarTheme: const AppBarTheme(backgroundColor: bg, centerTitle: false),
        navigationBarTheme: NavigationBarThemeData(
            backgroundColor: const Color(0xFF091414), indicatorColor: teal.withValues(alpha: 0.2)),
      ),
      home: const Root(),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    ble.addListener(_onBle);
  }

  @override
  void dispose() {
    ble.removeListener(_onBle);
    super.dispose();
  }

  void _onBle() {
    final n = ble.takeNotice();
    if (n != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ble, updates, favorites]),
      builder: (context, _) {
        if (ble.phase == Phase.needPin) return const PinPage();
        if (ble.phase != Phase.ready) return const ConnectPage();
        final pages = [const LivePage(), const SettingsPage(), const ModesPage(), const HistoryPage()];
        return Scaffold(
          body: SafeArea(child: pages[tab]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [
              const NavigationDestination(icon: Icon(Icons.speed), label: 'En vivo'),
              NavigationDestination(
                  icon: Badge(
                      isLabelVisible: updates.appUpdate || updates.displayUpdate(ble.board, ble.cfg.ver) != null,
                      child: const Icon(Icons.settings)),
                  label: 'Ajustes'),
              const NavigationDestination(icon: Icon(Icons.flag), label: 'Modos'),
              const NavigationDestination(icon: Icon(Icons.history), label: 'Historial'),
            ],
          ),
        );
      },
    );
  }
}
