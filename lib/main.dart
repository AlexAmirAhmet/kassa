import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'crash.dart';
import 'store.dart';
import 'sync.dart';
import 'ui/lock.dart';
import 'ui/more.dart';
import 'ui/op_form.dart';
import 'ui/server.dart';
import 'ui/tabs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Crash.install();
  lastCrash = await Crash.takeLast();
  runApp(const KassaApp());
}

/// Текст прошлого падения: показываем один раз при запуске.
String? lastCrash;

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final ac = dark ? const Color(0xFF7EA9FF) : const Color(0xFF2459D6);
  final bg = dark ? const Color(0xFF0D0E10) : const Color(0xFFF5F5F3);
  final sf = dark ? const Color(0xFF15171A) : Colors.white;
  final ink = dark ? const Color(0xFFE8E9EB) : const Color(0xFF14161A);
  final line = dark ? const Color(0xFF26292D) : const Color(0xFFE2E2DF);
  final scheme = ColorScheme.fromSeed(seedColor: ac, brightness: b).copyWith(
    primary: ac,
    onPrimary: bg,
    surface: bg,
    onSurface: ink,
    surfaceContainerLow: sf,
    surfaceContainer: sf,
    surfaceContainerHigh: sf,
    error: dark ? const Color(0xFFF07D76) : const Color(0xFFC03A34),
  );
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    dividerColor: line,
    appBarTheme: AppBarTheme(backgroundColor: bg, surfaceTintColor: Colors.transparent, elevation: 0),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: sf,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: ac)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(side: BorderSide(color: line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    ),
    chipTheme: ChipThemeData(side: BorderSide(color: line), shape: const StadiumBorder()),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: bg, indicatorColor: ac.withValues(alpha: 0.15), height: 64),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: bg, surfaceTintColor: Colors.transparent),
  );
}

class KassaApp extends StatelessWidget {
  const KassaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Касса',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: ThemeMode.system,
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Root(),
      );
}

/// Загрузка данных, PIN и блокировка после минуты в фоне.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  bool unlocked = false;
  bool later = false;
  DateTime? pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.load();
    checkUpdateSilently();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) pausedAt = DateTime.now();
    if (s == AppLifecycleState.resumed) {
      if (pausedAt != null && DateTime.now().difference(pausedAt!) > const Duration(minutes: 1)) {
        setState(() => unlocked = false);
      }
      checkUpdateSilently();
      store.syncNow();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          final crash = lastCrash;
          if (crash != null) return CrashScreen(text: crash, onContinue: () => setState(() => lastCrash = null));
          if (!store.loaded) return const Scaffold(body: SizedBox());
          if (!unlocked) {
            return PinScreen(
              mode: store.data.pin == null ? PinMode.set : PinMode.enter,
              onDone: () => setState(() => unlocked = true),
            );
          }
          if (serverConfigured && !store.loggedIn && !later) {
            return LoginScreen(onLater: () => setState(() => later = true), onDone: () => setState(() {}));
          }
          return const Shell();
        },
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    List<Widget> mk() => [
      HomeTab(goTab: (i) => setState(() => tab = i)),
      // Без const: вкладки перестраиваются при каждом изменении данных.
      // ignore: prefer_const_constructors
      RequestsTab(),
      // ignore: prefer_const_constructors
      PeopleTab(),
      // ignore: prefer_const_constructors
      JournalTab(),
      // ignore: prefer_const_constructors
      MoreTab(),
    ];
    return AnimatedBuilder(animation: store, builder: (context, _) => Scaffold(
      appBar: AppBar(
        toolbarHeight: 60,
        titleSpacing: 16,
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Мердан', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
          Text('казначей · главный сейф', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400)),
        ]),
        actions: const [SyncChip()],
      ),
      body: SafeArea(top: false, child: IndexedStack(index: tab, children: mk())),
      floatingActionButton: store.data.ops.isEmpty
          ? null
          : FloatingActionButton(onPressed: () => openOpForm(context), shape: const CircleBorder(), child: const Icon(Icons.add)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.inbox_outlined), label: 'Заявки'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Люди'),
          NavigationDestination(icon: Icon(Icons.list), label: 'Журнал'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Ещё'),
        ],
      ),
    ));
  }
}
