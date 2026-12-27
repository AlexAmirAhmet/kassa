import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';

// Рамка приложения (сборка 34, утверждённые демо 27.12):
// «Назад» полосой внизу, окно режима проверки, сиреневые края демо-режима, окно темы.

final navKey = GlobalKey<NavigatorState>();
final msgKey = GlobalKey<ScaffoldMessengerState>();

/// Системный синий: «Назад», кнопка «Вернуть», ссылки.
Color sysBlue(BuildContext c) => Theme.of(c).colorScheme.primary;

/// Сиреневый демо-режима.
Color demoLilac(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFFA98BE0) : const Color(0xFF5B2BA6);

/// Мерцание краёв демо-режима: тёмно-фиолетовый.
const kDemoViolet = Color(0xFF5B2BA6);

/// Коралловая кнопка «↩ Сердар» в режиме проверки.
Color coral(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFFFF8A75) : const Color(0xFFD0543C);

/// Крупные суммы: в тёмной теме тонкие, в светлой — обычные (на ступень жирнее).
FontWeight thinW(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? FontWeight.w300 : FontWeight.w400;

/// Внутренний экран: без стрелки наверху, внизу во всю ширину полоса «← Назад».
class VRoute<T> extends MaterialPageRoute<T> {
  VRoute({required super.builder, super.settings});

  @override
  bool get impliesAppBarDismissal => false;

  @override
  Widget buildContent(BuildContext context) => Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Column(children: [
          Expanded(child: super.buildContent(context)),
          const BackBar(),
        ]),
      );
}

class BackBar extends StatelessWidget {
  const BackBar({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // Клавиатура открыта — полоса не нужна, системная «назад» работает.
    if (MediaQuery.of(context).viewInsets.bottom > 0) return const SizedBox.shrink();
    return Material(
      color: c.surfaceContainer,
      child: InkWell(
        onTap: () => Navigator.maybePop(context),
        child: Container(
          height: 56,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.onSurface.withValues(alpha: 0.12)))),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.arrow_back, size: 20, color: sysBlue(context)),
            const SizedBox(width: 8),
            Text(tx('Назад'), style: TextStyle(fontSize: 16, color: sysBlue(context))),
          ]),
        ),
      ),
    );
  }
}

/// Режим проверки: на последнем шаге — «Это не ваша территория».
bool _guardOpen = false;
Future<void> showGuard([BuildContext? context]) async {
  final ctx = context ?? navKey.currentContext;
  if (ctx == null || _guardOpen) return;
  _guardOpen = true;
  try {
    await showDialog<void>(
      context: ctx,
      builder: (c) => AlertDialog(
        icon: Icon(Icons.shield_outlined, size: 30, color: coral(c)),
        title: Text(tx('Это не ваша территория')),
        content: Text(txf('Вы в режиме проверки — аккаунт {0}. Здесь можно смотреть и нажимать, но ничего не сохраняется и не отправляется: ни заявки, ни подтверждения, ни заметки.', [store.myName])),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tx('Понятно')))],
      ),
    );
  } finally {
    _guardOpen = false;
  }
}

/// В режиме проверки — окно и false; иначе true. Для действий мимо store.commit (фото, Excel, приглашения).
bool guardOk([BuildContext? c]) {
  if (store.checking && !store.demo) {
    showGuard(c);
    return false;
  }
  return true;
}

/// Края экрана мягко пульсируют сиреневым, пока включён демо-режим.
class DemoEdges extends StatefulWidget {
  final Widget child;
  const DemoEdges({super.key, required this.child});
  @override
  State<DemoEdges> createState() => _DemoEdgesState();
}

class _DemoEdgesState extends State<DemoEdges> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          final on = store.demo;
          final still = MediaQuery.of(c).disableAnimations;
          if (on && !still && !a.isAnimating) a.repeat(reverse: true);
          if ((!on || still) && a.isAnimating) a.stop();
          return Stack(children: [
            widget.child,
            if (on)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: a,
                    builder: (c, _) {
                      // Еле заметно и только по краям: полоса до полсантиметра, плавно в прозрачность (демо 27.12).
                      final t = still ? 0.5 : 0.35 + 0.4 * Curves.easeInOut.transform(a.value);
                      final g = [kDemoViolet.withValues(alpha: t), kDemoViolet.withValues(alpha: 0)];
                      const w = 20.0;
                      Widget band(Alignment from, Alignment to) => DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: from, end: to, colors: g)));
                      return Stack(children: [
                        Positioned(left: 0, right: 0, top: 0, height: w, child: band(Alignment.topCenter, Alignment.bottomCenter)),
                        Positioned(left: 0, right: 0, bottom: 0, height: w, child: band(Alignment.bottomCenter, Alignment.topCenter)),
                        Positioned(left: 0, top: 0, bottom: 0, width: w, child: band(Alignment.centerLeft, Alignment.centerRight)),
                        Positioned(right: 0, top: 0, bottom: 0, width: w, child: band(Alignment.centerRight, Alignment.centerLeft)),
                      ]);
                    },
                  ),
                ),
              ),
          ]);
        },
      );
}

/// Перестроить весь экран (и const-виджеты): толщина шрифта зависит от темы.
void rebuildAll() {
  final root = navKey.currentContext;
  if (root == null) return;
  void r(Element e) {
    e.markNeedsBuild();
    e.visitChildren(r);
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = navKey.currentContext;
    if (c is Element) c.visitChildren(r);
  });
}

Future<void> _setTheme(String v) async {
  await setTheme(v);
  rebuildAll();
}

/// Тема оформления: окно по центру, матовое стекло; выбор сразу перекрашивает экран для пробы.
Future<void> showThemeDialog(BuildContext context) async {
  final was = themeN.value;
  final ok = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tx('Отмена'),
    barrierColor: Colors.black.withValues(alpha: 0.30), // затемнение вокруг 30 % (демо 27.12)
    pageBuilder: (c, _, __) => ValueListenableBuilder<String>(
      valueListenable: themeN,
      builder: (c, t, _) {
        final cs = Theme.of(c).colorScheme;
        Widget opt(String v, String label, IconData ic) {
          final on = t == v;
          return Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                side: BorderSide(color: on ? cs.primary : cs.onSurface.withValues(alpha: 0.25), width: on ? 1.5 : 1),
                foregroundColor: on ? cs.primary : cs.onSurface,
              ),
              onPressed: () => _setTheme(v),
              icon: Icon(ic, size: 20),
              label: Text(tx(label)),
            ),
          );
        }

        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            // Матовое стекло: прозрачность 29 %, размытие только внутри окна 13 px.
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 13, sigmaY: 13),
              child: Material(
              color: cs.surfaceContainer.withValues(alpha: 0.71),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: isLight(c) ? edgeC(c) : cs.onSurface.withValues(alpha: 0.15), width: edgeW(c))),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tx('Тема оформления'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text(tx('Выберите — экран сразу покажет, как это выглядит.'), style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: 0.7))),
                  const SizedBox(height: 14),
                  Row(children: [opt('dark', 'Тёмная', Icons.dark_mode_outlined), const SizedBox(width: 8), opt('light', 'Светлая', Icons.light_mode_outlined)]),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tx('Отмена')))),
                    Expanded(child: FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tx('Утвердить')))),
                  ]),
                ]),
              ),
            ),
            ),
            ),
          ),
        );
      },
    ),
  );
  if (ok != true && themeN.value != was) await _setTheme(was);
}

/// Экран открылся по нажатию на уведомление — показать запись (ждём, пока приложение готово).
final pendingOpen = ValueNotifier<String?>(null);

/// Кнопка «Демо» в шапке: включить песочницу или выйти из неё.
class DemoChip extends StatelessWidget {
  const DemoChip({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: store, builder: (c, _) => _chip(c));

  Widget _chip(BuildContext context) {
    final on = store.demo;
    final col = on ? demoLilac(context) : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: col,
          side: BorderSide(color: on ? col : col.withValues(alpha: 0.35)),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () async {
          final m = ScaffoldMessenger.of(context);
          if (store.demo) {
            await store.exitDemo();
            m
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(tx('Демо стёрто — показано настоящее')), behavior: SnackBarBehavior.floating));
          } else {
            store.enterDemo();
            m
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(tx('Демо-режим: можно всё, ничего не уходит в учёт. При выходе всё сотрётся.')), behavior: SnackBarBehavior.floating));
          }
        },
        child: Text(tx(on ? 'Демо · выйти' : 'Демо'), style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}

/// Крупные цифры: в тёмной теме тонкие, в светлой — обычные (шрифт на ступень жирнее).
FontWeight get kThin => themeN.value == 'light' ? FontWeight.w400 : FontWeight.w300;

bool isLight(BuildContext c) => Theme.of(c).brightness == Brightness.light;

/// Края плиток и полей: в светлой теме графит 1,5 px, в тёмной — как раньше.
Color edgeC(BuildContext c) => isLight(c) ? const Color(0xFF8F8A80) : Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.12);
double edgeW(BuildContext c) => isLight(c) ? 1.5 : 1.0;

/// Заголовки: в светлой теме полужирные, в тёмной — средние, как раньше.
FontWeight get kMid => themeN.value == 'light' ? FontWeight.w600 : FontWeight.w500;
