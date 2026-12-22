import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'crash.dart';
import 'store.dart';
import 'sync.dart';
import 'ui/lock.dart';
import 'ui/more.dart';
import 'ui/op_form.dart';
import 'ui/roles.dart';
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

typedef _Tab = (String, IconData, Widget, int);

class _ShellState extends State<Shell> {
  int tab = 0;
  String? lastRole;

  // Без const: вкладки должны перестраиваться при каждом изменении данных.
  // ignore: prefer_const_constructors
  List<_Tab> _tabs() {
    final d = store.data, me = store.me;
    void go(int i) => setState(() => tab = i);
    final openReq = d.ops.where((o) => o.st == 'pend' || o.st == 'query').length;
    final myQuery = d.ops.where((o) => o.who == me && o.st == 'query').length;
    switch (store.role) {
      case 'employee':
        return [
          ('Главная', Icons.home_outlined, EmpHomeTab(toRequests: () => go(1)), 0),
          ('Мои заявки', Icons.inbox_outlined, MyRequestsTab(), myQuery),
          ('Ещё', Icons.more_horiz, RoleMoreTab([]), 0),
        ];
      case 'ceo':
        final unread = d.reports.where((r) => r.st == 'Отправлен').length;
        final wait = d.people.where((p) => p.st == 'wait').length;
        return [
          ('Обзор', Icons.bar_chart, CeoHomeTab(toReports: () => go(1)), 0),
          ('Отчёты', Icons.receipt_long_outlined, CeoReportsTab(), unread),
          ('Движения', Icons.swap_horiz, CeoMovesTab(), myQuery),
          ('Люди', Icons.people_outline, PeopleTab(), 0),
          ('Ещё', Icons.more_horiz, RoleMoreTab([('Новые люди', 'Утвердить или отклонить', ApproveScreen(), wait), ('Лимиты', 'Сколько можно взять без согласия', CeoLimitsScreen(), 0)]), wait),
        ];
      case 'admin':
        final openT = d.tickets.where((t) => t.st != 'Решено').length;
        return [
          ('Люди', Icons.manage_accounts_outlined, AdminUsersTab(), 0),
          ('Обращения', Icons.chat_bubble_outline, AdminTicketsTab(), openT),
          ('Сервер', Icons.dns_outlined, AdminServerTab(), 0),
          ('Мои', Icons.person_outline, EmpHomeTab(toRequests: () {}), myQuery),
          ('Ещё', Icons.more_horiz, RoleMoreTab([('Режим проверки', 'Посмотреть приложение глазами другого', const ViewAsScreen(), 0)]), 0),
        ];
      default:
        return [
          ('Главная', Icons.home_outlined, HomeTab(goTab: go), 0),
          ('Заявки', Icons.inbox_outlined, RequestsTab(), openReq),
          ('Люди', Icons.people_outline, PeopleTab(), 0),
          ('Журнал', Icons.list, JournalTab(), 0),
          ('Ещё', Icons.more_horiz, MoreTab(), 0),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          if (lastRole != store.role) {
            lastRole = store.role;
            tab = 0;
          }
          final tabs = _tabs();
          if (tab >= tabs.length) tab = 0;
          final roleLabel = {'employee': 'сотрудник', 'ceo': 'CEO', 'admin': 'администратор'}[store.role] ?? 'казначей · главный сейф';
          return Scaffold(
            appBar: AppBar(
              toolbarHeight: 60,
              titleSpacing: 16,
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(store.myName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                Text(roleLabel, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400)),
              ]),
              actions: const [SyncChip()],
            ),
            // KeyedSubtree: при каждом изменении данных вкладки строятся заново.
            body: SafeArea(top: false, child: Column(children: [if (store.checking) CheckBanner() // ignore: prefer_const_constructors
            , Expanded(child: IndexedStack(index: tab, children: [for (final t in tabs) KeyedSubtree(key: ValueKey('${store.role}${t.$1}'), child: t.$3)]))])),
            floatingActionButton: store.isTreasurer && store.data.ops.isNotEmpty
                ? FloatingActionButton(onPressed: () => openOpForm(context), shape: const CircleBorder(), child: const Icon(Icons.add))
                : null,
            bottomNavigationBar: NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(
                    icon: Badge(isLabelVisible: t.$4 > 0, label: Text('${t.$4}'), child: Icon(t.$2)),
                    label: t.$1,
                  ),
              ],
            ),
          );
        },
      );
}
