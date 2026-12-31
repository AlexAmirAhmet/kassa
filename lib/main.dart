import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'crash.dart';
import 'i18n.dart';
import 'models.dart';
import 'store.dart';
import 'sync.dart';
import 'trainer.dart';
import 'ui/trainer.dart';
import 'ui/upd_freq.dart';
import 'ui/snow.dart';
import 'update.dart';
import 'ui/common.dart';
import 'ui/contacts.dart';
import 'ui/dash.dart';
import 'ui/frame.dart';
import 'push.dart';
import 'ui/lock.dart';
import 'ui/rules.dart';
import 'ui/more.dart';
import 'ui/op_form.dart';
import 'ui/roles.dart';
import 'ui/server.dart';
import 'ui/tabs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Crash.install();
  lastCrash = await Crash.takeLast();
  crashToSend = lastCrash;
  await loadLang();
  await loadTheme();
  Store.onDemoWrite = trainer.onWrite;
  runApp(const KassaApp());
}

/// Текст прошлого падения: показываем один раз при запуске.
String? lastCrash;

/// И отправляем на сервер, когда есть вход (для коннектора Claude).
String? crashToSend;

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  // Светлая тема — кремовая, края графит 1,5 px (утверждённое демо 27.12). Тёмная — без изменений.
  final ac = dark ? const Color(0xFF7EA9FF) : const Color(0xFF2F5FD0);
  final bg = dark ? const Color(0xFF0D0E10) : const Color(0xFFEFE6D3);
  final sf = dark ? const Color(0xFF15171A) : const Color(0xFFF8F1E3);
  final ink = dark ? const Color(0xFFE8E9EB) : const Color(0xFF241F18);
  final line = dark ? const Color(0xFF26292D) : const Color(0xFF8F8A80);
  final line2 = dark ? const Color(0xFF3A3D44) : const Color(0xFF8F8A80);
  final bw = dark ? 1.0 : 1.5;
  final scheme = ColorScheme.fromSeed(seedColor: ac, brightness: b).copyWith(
    primary: ac,
    onPrimary: bg,
    surface: bg,
    onSurface: ink,
    surfaceContainerLow: sf,
    surfaceContainer: sf,
    surfaceContainerHigh: sf,
    error: dark ? const Color(0xFFF07D76) : const Color(0xFFC2453C),
    outline: line2,
    onSurfaceVariant: dark ? null : const Color(0xFF7A6D5A),
  );
  // В светлой теме шрифт на ступень жирнее.
  final typo = Typography.material2021(platform: TargetPlatform.android);
  final text = dark ? typo.white : _bolder(typo.black.apply(bodyColor: ink, displayColor: ink));
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line, width: bw));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: bg,
    dividerColor: dark ? line : const Color(0xFFD6C9AF),
    appBarTheme: AppBarTheme(backgroundColor: bg, surfaceTintColor: Colors.transparent, elevation: 0),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: sf,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: ac, width: bw)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(side: BorderSide(color: line, width: bw), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    ),
    // Правило цвета: кнопки без заливки — тонкая рамка, синим только значок или слово.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        disabledBackgroundColor: Colors.transparent,
        side: BorderSide(color: line2, width: bw),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.all(Colors.transparent),
      side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: s.contains(WidgetState.selected) ? ac : line2, width: bw)),
      labelStyle: TextStyle(color: ink.withValues(alpha: 0.7)),
      secondaryLabelStyle: TextStyle(color: ac),
      showCheckmark: false,
      shape: const StadiumBorder(),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bg,
      indicatorColor: Colors.transparent,
      height: 64,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? ac : ink.withValues(alpha: 0.6))),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11, color: s.contains(WidgetState.selected) ? ac : ink.withValues(alpha: 0.6))),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: bg, surfaceTintColor: Colors.transparent),
  );
}

/// Каждый стиль на ступень жирнее (светлая тема).
TextTheme _bolder(TextTheme t) {
  TextStyle? b(TextStyle? s) => s?.copyWith(fontWeight: FontWeight.values[((s.fontWeight ?? FontWeight.w400).index + 1).clamp(0, 8)]);
  return t.copyWith(
    displayLarge: b(t.displayLarge),
    displayMedium: b(t.displayMedium),
    displaySmall: b(t.displaySmall),
    headlineLarge: b(t.headlineLarge),
    headlineMedium: b(t.headlineMedium),
    headlineSmall: b(t.headlineSmall),
    titleLarge: b(t.titleLarge),
    titleMedium: b(t.titleMedium),
    titleSmall: b(t.titleSmall),
    bodyLarge: b(t.bodyLarge),
    bodyMedium: b(t.bodyMedium),
    bodySmall: b(t.bodySmall),
    labelLarge: b(t.labelLarge),
    labelMedium: b(t.labelMedium),
    labelSmall: b(t.labelSmall),
  );
}

class KassaApp extends StatelessWidget {
  const KassaApp({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: Listenable.merge([langN, themeN]), builder: (c, _) => _app(langN.value));

  Widget _app(String l) => MaterialApp(
        title: 'Vault',
        navigatorKey: navKey,
        scaffoldMessengerKey: msgKey,
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: themeN.value == 'light' ? ThemeMode.light : ThemeMode.dark,
        locale: Locale(l == 'en' || l == 'uz' ? l : 'ru'),
        // Всё содержимое — над системными кнопками телефона (три кнопки или жесты), на любом устройстве.
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final b = mq.viewPadding.bottom;
          if (child == null) return const SizedBox();
          // Крупный шрифт в настройках телефона: растим до 1,25, дальше — экраны не помещаются.
          child = MediaQuery.withClampedTextScaling(minScaleFactor: 0.9, maxScaleFactor: 1.25, child: SnowLayer(child: DemoEdges(child: TrainerBar(child: child))));
          if (b <= 0) return child;
          return ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: Padding(
              padding: EdgeInsets.only(bottom: b),
              child: MediaQuery(
                data: mq.removePadding(removeBottom: true).removeViewPadding(removeBottom: true).copyWith(viewInsets: mq.viewInsets.copyWith(bottom: (mq.viewInsets.bottom - b).clamp(0.0, double.infinity))),
                child: child,
              ),
            ),
          );
        },
        supportedLocales: const [Locale('ru'), Locale('en'), Locale('uz')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Root(),
      );
}

/// Загрузка данных и вход по отпечатку. Блокировка — только после полного закрытия приложения.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  bool unlocked = false;
  bool later = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Store.onGuard = () => showGuard();
    store.load();
    checkUpdateSilently();
    initPush();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Свернуть, шторка, другое приложение, выключенный экран — не блокируют.
    if (s == AppLifecycleState.resumed) {
      checkUpdateSilently();
      store.syncNow();
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
      valueListenable: langN,
      builder: (c, l, _) => KeyedSubtree(key: ValueKey('lang$l'), child: _body()));

  Widget _body() => AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          final crash = lastCrash;
          if (crash != null) return CrashScreen(text: crash, onContinue: () => setState(() => lastCrash = null));
          if (!store.loaded) return const Scaffold(body: SizedBox());
          if (!unlocked && store.needLock) return LockScreen(onDone: () => setState(() => unlocked = true));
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
  String? lastUi;
  bool fab = true;

  @override
  void initState() {
    super.initState();
    updateAvail.addListener(_onUpdate);
    pendingOpen.addListener(_onOpen);
    _onUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onOpen();
      final cr = crashToSend;
      if (cr != null) {
        crashToSend = null;
        store.sendCrash(cr, '$kBuild');
      }
      if (mounted) askBio(context);
    });
    store.addListener(_rules);
  }

  /// «Правила кассы»: кто не прочитал — показать после входа (данные человека могут прийти позже, поэтому слушаем store).
  void _rules() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) askRules(context);
      });

  @override
  void dispose() {
    updateAvail.removeListener(_onUpdate);
    pendingOpen.removeListener(_onOpen);
    store.removeListener(_rules);
    super.dispose();
  }

  // Нажали на уведомление — открыть запись.
  void _onOpen() {
    final id = pendingOpen.value;
    if (id == null || !mounted) return;
    pendingOpen.value = null;
    store.syncNow().whenComplete(() {
      if (!mounted) return;
      final i = store.data.ops.indexWhere((o) => o.id == id);
      if (i >= 0) showOpSheet(context, store.data.ops[i]);
    });
  }

  // Новая версия на сервере — сразу окно «Обновить», у всех ролей.
  void _onUpdate() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) promptUpdate(context);
      });

  // Без const: вкладки должны перестраиваться при каждом изменении данных.
  // ignore: prefer_const_constructors
  List<_Tab> _tabs() {
    final d = store.data, me = store.me;
    void go(int i) => setState(() => tab = i);
    final openReq = d.ops.where((o) => o.st == 'pend' || o.st == 'query' || o.st == 'draft').length + d.fixRequests().length;
    final myQuery = d.ops.where((o) => o.who == me && o.st == 'query').length;
    final mine = ('Мои заявки', Icons.inbox_outlined, MyRequestsTab(), myQuery);
    final link = ('Связь', Icons.call_outlined, ContactsTab(), 0);
    if (store.selfSpace) {
      // Пространство «Сотрудник»: свои операции, долг, подотчёт, заявки.
      return [
        ('Главная', Icons.home_outlined, EmpHomeTab(toRequests: () => go(1)), 0),
        if (store.role == 'ceo') ('Мои движения', Icons.swap_horiz, CeoMovesTab(), 0) else mine,
        link,
        ('Ещё', Icons.more_horiz, RoleMoreTab([], tickets: store.role != 'admin'), 0),
      ];
    }
    switch (store.role) {
      case 'employee':
        return [
          ('Главная', Icons.home_outlined, EmpHomeTab(toRequests: () => go(1)), 0),
          mine,
          link,
          ('Ещё', Icons.more_horiz, RoleMoreTab([]), 0),
        ];
      case 'ceo':
        final unread = d.reports.where((r) => r.st == 'Отправлен').length;
        final wait = d.people.where((p) => p.st == 'wait').length;
        return [
          ('Обзор', Icons.donut_large_outlined, CeoHomeTab(toReports: () => go(1)), 0),
          ('Отчёты', Icons.receipt_long_outlined, CeoReportsTab(), unread),
          ('Люди', Icons.people_outline, PeopleTab(), 0),
          link,
          ('Ещё', Icons.more_horiz, RoleMoreTab([('Новые люди', 'Утвердить или отклонить', ApproveScreen(), wait), ('Месячные лимиты', 'Вместо зарплаты: сколько \$ в месяц', MonthlyLimitsScreen(), 0), ('Лимиты', 'Сколько можно держать без согласия, в \$', CeoLimitsScreen(), 0), ('Учётный курс', 'По нему считается расчётная сумма', AcctRateScreen(), 0)]), wait),
        ];
      case 'admin':
        final openT = d.tickets.where((t) => t.st != 'Решено').length;
        return [
          ('Люди', Icons.people_outline, AdminUsersTab(listOnly: true), 0),
          ('Обращения', Icons.chat_bubble_outline, AdminTicketsTab(), openT),
          ('Сервер', Icons.dns_outlined, AdminServerTab(), 0),
          link,
          ('Ещё', Icons.more_horiz, RoleMoreTab([('Права доступа', 'Кто CEO, менеджер, администратор', Scaffold(appBar: AppBar(), body: AdminUsersTab()), 0), ('Режим проверки', 'Посмотреть приложение глазами другого', const ViewAsScreen(), 0), ('Частота обновлений', 'Как часто сборка приходит остальным', const UpdateFreqScreen(), 0), ('Зимняя тема', 'Снег у всех: включить и настроить', const SnowScreen(), 0)], tickets: false), 0),
        ];
      default:
        return [
          ('Главная', Icons.home_outlined, HomeTab(goTab: go), 0),
          ('Заявки', Icons.inbox_outlined, RequestsTab(), openReq),
          // «Люди | Журнал» в одной вкладке (утверждённое демо 25.12): внизу 5 вкладок.
          ('Журнал', Icons.format_list_bulleted, PeopleJournalTab(), 0),
          link,
          ('Ещё', Icons.more_horiz, MoreTab(), 0),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final ui = '${store.role}/${store.selfSpace}';
          if (lastUi != ui) {
            lastUi = ui;
            tab = 0;
          }
          final tabs = _tabs();
          if (tab >= tabs.length) tab = 0;
          final c = Theme.of(context).colorScheme;
          final pill = roleColor(context, store.uiRole);
          return Scaffold(
            appBar: AppBar(
              toolbarHeight: 66,
              titleSpacing: 16,
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Tx(store.myName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.1)),
                // Под именем: демо (сиреневым), режим проверки (серым), замена должности.
                if (store.demo)
                  Padding(padding: const EdgeInsets.only(top: 2), child: Tx('демо: ничего не уходит в учёт', style: TextStyle(fontSize: 12, color: demoLilac(context))))
                else if (store.checking)
                  const Padding(padding: EdgeInsets.only(top: 2), child: Muted('режим проверки', size: 12))
                else if (store.deputy)
                  Padding(padding: const EdgeInsets.only(top: 2), child: Muted(txf('замещает {0}', [store.data.nm(store.data.handFrom!)]), size: 12)),
                if (!store.hasSpaces && !store.checking && !store.demo) const SizedBox(height: 4),
                if (!store.hasSpaces && !store.checking && !store.demo)
                  Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(color: pill.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                  child: Tx(rightsNames[store.uiRole] ?? store.uiRole, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: pill)),
                ),
              ]),
              actions: [if (store.checking && !store.demo) CheckBackButton(), if (store.loggedIn) const DemoChip(), if (!store.demo) const SyncChip()], // ignore: prefer_const_constructors
            ),
            // KeyedSubtree: при каждом изменении данных вкладки строятся заново.
            body: SafeArea(
              top: false,
              child: NotificationListener<UserScrollNotification>(
                // Кнопка «+» прячется, пока листаешь вниз, и не закрывает суммы.
                onNotification: (n) {
                  final show = n.direction != ScrollDirection.reverse;
                  if (n.direction != ScrollDirection.idle && show != fab) setState(() => fab = show);
                  return false;
                },
                child: Column(children: [
                  // Без const: подсветка должна меняться вместе с пространством.
                  if (store.hasSpaces) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: SpaceSwitch(key: ValueKey('sw${store.selfSpace}'))),
                  Expanded(child: IndexedStack(index: tab, children: [for (final t in tabs) KeyedSubtree(key: ValueKey('$ui${t.$1}'), child: t.$3)])),
                ]),
              ),
            ),
            // У менеджера «+» нет: операции кассы — кнопками на главной, «Взял / Положил» — в пространстве «Сотрудник».
            floatingActionButton: null,
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(border: isLight(context) ? Border(top: BorderSide(color: edgeC(context), width: edgeW(context))) : null),
              child: NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(
                    icon: Badge(isLabelVisible: t.$4 > 0, label: Tx('${t.$4}'), child: Icon(t.$2)),
                    label: tx(t.$1),
                  ),
              ],
            ),
            ),
          );
        },
      );
}

/// Цвет плашки роли в шапке.
Color roleColor(BuildContext c, String role) {
  final dark = Theme.of(c).brightness == Brightness.dark;
  switch (role) {
    case 'treasurer':
      return Theme.of(c).colorScheme.primary;
    case 'ceo':
      return dark ? const Color(0xFFE2B65C) : const Color(0xFFA86A12);
    case 'admin':
      return dark ? const Color(0xFFB9A3FF) : const Color(0xFF6A4CC8);
    default:
      return Theme.of(c).colorScheme.onSurface;
  }
}



/// Переключатель «своя роль / Сотрудник». Ширина — по надписям; длинная переносится,
/// и переключатель становится выше, чтобы текст был внутри рамки.
class SpaceSwitch extends StatelessWidget {
  const SpaceSwitch({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final work = rightsNames[store.role] ?? store.role;
    const self = 'Сотрудник';
    Widget seg(String v, String label, BorderRadius r) {
      final on = (store.selfSpace ? 'self' : 'work') == v;
      return Expanded(
        flex: label.length.clamp(6, 40),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: on ? c.primary : Colors.transparent)),
          child: InkWell(
            borderRadius: r,
            onTap: () => store.setSpace(v),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Center(child: Tx(label, textAlign: TextAlign.center, softWrap: true, style: TextStyle(fontSize: 15, fontWeight: on ? kMid : FontWeight.w400, height: 1.2, color: on ? c.primary : c.onSurface.withValues(alpha: 0.6)))),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(border: Border.all(color: isLight(context) ? edgeC(context) : c.outline.withValues(alpha: 0.6), width: edgeW(context)), borderRadius: BorderRadius.circular(24)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          seg('work', work, const BorderRadius.horizontal(left: Radius.circular(23))),
          VerticalDivider(width: 1, thickness: edgeW(context), color: isLight(context) ? edgeC(context) : c.outline.withValues(alpha: 0.6)),
          seg('self', self, const BorderRadius.horizontal(right: Radius.circular(23))),
        ]),
      ),
    );
  }
}
