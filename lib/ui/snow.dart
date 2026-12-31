import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../i18n.dart';
import '../store.dart';
import 'common.dart';

// Зимняя тема «Тишина и иней» (сборка 43, утверждено 31.12): мелкие чёткие точки вдали, мягкие хлопья ближе,
// примерно каждая пятая — маленький чёткий кристалл с короткими ветками, медленно кружится и иногда поблёскивает.
// Включает только администратор, видят все. Нажатиям не мешает (IgnorePointer). Если в телефоне выключена
// анимация — снег стоит на месте. По умолчанию: скорость 70%, интенсивность 40, яркость 100%.

class _P {
  bool crystal = false;
  double x = 0, y = 0, z = 0, r = 1, v = 0.3, a = 0.5, d = 0, rot = 0, vr = 0, tw = 0;
  bool soft = false;
}

class SnowLayer extends StatefulWidget {
  final Widget child;
  const SnowLayer({super.key, required this.child});
  @override
  State<SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<SnowLayer> with SingleTickerProviderStateMixin {
  final _rnd = Random();
  final List<_P> _ps = [];
  late final Ticker _tick = createTicker(_onTick);
  final _frame = ValueNotifier<int>(0);
  Size _size = Size.zero;
  Duration _last = Duration.zero;
  double _t = 0;

  @override
  void initState() {
    super.initState();
    store.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    store.removeListener(_sync);
    _tick.dispose();
    _frame.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _cfg => store.snow;
  bool get _on => _cfg['on'] == true;
  double get _speed => ((_cfg['sp'] as num?)?.toDouble() ?? 70) / 100;
  int get _count => (_cfg['n'] as num?)?.toInt() ?? 40;
  double get _bright => ((_cfg['br'] as num?)?.toDouble() ?? 100) / 70;

  bool _stillFlag = false; // «анимация выключена» в телефоне — берётся в build
  bool get _still => _stillFlag;

  void _sync() {
    if (!mounted) return;
    if (!_on) {
      if (_tick.isActive) _tick.stop();
      if (_ps.isNotEmpty) {
        _ps.clear();
        _frame.value++;
      }
      setState(() {});
      return;
    }
    setState(() {});
    if (_size == Size.zero) return;
    while (_ps.length < _count) {
      _ps.add(_make(false));
    }
    if (_ps.length > _count) _ps.removeRange(_count, _ps.length);
    if (_still) {
      if (_tick.isActive) _tick.stop();
      _frame.value++;
    } else if (!_tick.isActive) {
      _last = Duration.zero;
      _tick.start();
    }
  }

  _P _make(bool top) {
    final p = _P()
      ..z = _rnd.nextDouble()
      ..crystal = _rnd.nextDouble() < 0.22
      ..d = _rnd.nextDouble() * pi * 2
      ..rot = _rnd.nextDouble() * pi * 2
      ..vr = (_rnd.nextDouble() - 0.5) * 0.006
      ..tw = _rnd.nextDouble() * pi * 2;
    // Размеры — в точках демо-телефона шириной 300; растут с шириной экрана, как утверждённые пропорции.
    final k = _size.width / 300;
    p.x = _rnd.nextDouble() * _size.width;
    p.y = top ? -10 : _rnd.nextDouble() * _size.height;
    if (p.crystal) {
      p.r = (2.4 + p.z * 2.2) * k;
      p.v = (0.15 + p.z * 0.28) * k;
      p.a = 0.6 + p.z * 0.3;
    } else {
      p.r = (p.z < 0.6 ? 0.6 + p.z * 0.8 : 1.4 + (p.z - 0.6) * 3.2) * k;
      p.v = (0.18 + p.z * 0.45) * k;
      p.a = p.z < 0.6 ? 0.6 : 0.35 + (1 - p.z) * 0.3;
      p.soft = p.z > 0.6;
    }
    return p;
  }

  void _onTick(Duration el) {
    if (!_on || _still) {
      _tick.stop();
      return;
    }
    final dt = _last == Duration.zero ? 1.0 : ((el - _last).inMicroseconds / 16667).clamp(0.2, 3.0);
    _last = el;
    _t += dt;
    final s = _speed * dt;
    final k = _size.width / 300;
    for (var i = 0; i < _ps.length; i++) {
      final p = _ps[i];
      p.d += 0.01 * s;
      p.y += p.v * s;
      p.x += sin(p.d) * (p.crystal ? 0.18 : 0.22) * (0.5 + p.z) * s * k;
      p.rot += p.vr * s;
      if (p.y > _size.height + 10) _ps[i] = _make(true);
      if (p.x > _size.width + 10) p.x = -10;
      if (p.x < -10) p.x = _size.width + 10;
    }
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final st = MediaQuery.maybeOf(context)?.disableAnimations == true;
    if (st != _stillFlag) {
      _stillFlag = st;
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    }
    if (!_on) return widget.child;
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: LayoutBuilder(builder: (c, box) {
            final sz = Size(box.maxWidth, box.maxHeight);
            if (sz != _size) {
              _size = sz;
              _ps.clear();
              WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
            }
            return RepaintBoundary(child: CustomPaint(size: sz, painter: _SnowPainter(_ps, _frame, () => _t, _bright)));
          }),
        ),
      ),
    ]);
  }
}

class _SnowPainter extends CustomPainter {
  final List<_P> ps;
  final double Function() t;
  final double bright;
  _SnowPainter(this.ps, ValueNotifier<int> frame, this.t, this.bright) : super(repaint: frame);

  static const _flake = Color(0xFFEEF3F9), _halo = Color(0xFFDFE8F3), _ice = Color(0xFFE6F0FB);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..isAntiAlias = true;
    final line = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.7 * size.width / 300;
    final tt = t();
    for (final p in ps) {
      if (p.crystal) {
        final a = (p.a * bright).clamp(0.0, 1.0);
        line.color = _ice.withValues(alpha: a);
        canvas.save();
        canvas.translate(p.x, p.y);
        canvas.rotate(p.rot);
        final path = Path();
        for (var k = 0; k < 6; k++) {
          final ang = k * pi / 3, ca = cos(ang), sa = sin(ang);
          path
            ..moveTo(0, 0)
            ..lineTo(ca * p.r, sa * p.r);
          final bx = ca * p.r * 0.55, by = sa * p.r * 0.55, l = p.r * 0.28;
          path
            ..moveTo(bx, by)
            ..lineTo(bx + cos(ang + 0.7) * l, by + sin(ang + 0.7) * l)
            ..moveTo(bx, by)
            ..lineTo(bx + cos(ang - 0.7) * l, by + sin(ang - 0.7) * l);
        }
        canvas.drawPath(path, line);
        final g = max(0.0, sin(tt * 0.03 + p.tw));
        if (g > 0.92) {
          fill.color = Colors.white.withValues(alpha: ((g - 0.92) * 10 * a).clamp(0.0, 1.0));
          canvas.drawCircle(Offset.zero, 1.1 * size.width / 300, fill);
        }
        canvas.restore();
      } else {
        if (p.soft) {
          fill.color = _halo.withValues(alpha: (p.a * 0.45 * bright).clamp(0.0, 1.0));
          canvas.drawCircle(Offset(p.x, p.y), p.r * 1.7, fill);
        }
        fill.color = _flake.withValues(alpha: (p.a * bright).clamp(0.0, 1.0));
        canvas.drawCircle(Offset(p.x, p.y), p.r, fill);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => old.bright != bright || old.ps != ps;
}

/// «Ещё → Зимняя тема» (только администратор): выключатель и три ползунка. Снег видят все.
class SnowScreen extends StatefulWidget {
  const SnowScreen({super.key});
  @override
  State<SnowScreen> createState() => _SnowScreenState();
}

class _SnowScreenState extends State<SnowScreen> {
  String err = '';

  Future<void> _save({bool? on, int? sp, int? n, int? br}) async {
    try {
      await store.setSnow(on: on, sp: sp, n: n, br: br);
      if (mounted) setState(() => err = '');
    } catch (e) {
      if (mounted) setState(() => err = saveErr(e));
    }
  }

  Widget _slider(String label, String unit, String key, int min, int max, int def, int step) {
    final v = ((store.snow[key] as num?)?.toInt() ?? def).clamp(min, max);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Tx(label, style: const TextStyle(fontSize: 15))), Text('$v$unit', style: const TextStyle(fontSize: 15))]),
        Slider(
          value: v.toDouble(),
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: (max - min) ~/ step,
          onChanged: (x) => store.setSnow(save: false, sp: key == 'sp' ? x.round() : null, n: key == 'n' ? x.round() : null, br: key == 'br' ? x.round() : null),
          onChangeEnd: (x) => _save(sp: key == 'sp' ? x.round() : null, n: key == 'n' ? x.round() : null, br: key == 'br' ? x.round() : null),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final on = store.snow['on'] == true;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
              const H1('Зимняя тема'),
              const Muted('«Тишина и иней»: хлопья и маленькие кристаллы. Включаете вы — снег видят все. Нажатиям не мешает.'),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: on,
                onChanged: (v) => _save(on: v),
                title: Tx(on ? 'Снег идёт у всех' : 'Снег выключен', style: const TextStyle(fontSize: 16)),
              ),
              _slider('Скорость', '%', 'sp', 20, 250, 70, 10),
              _slider('Интенсивность', '', 'n', 10, 200, 40, 10),
              _slider('Яркость', '%', 'br', 10, 100, 100, 5),
              if (MediaQuery.of(c).disableAnimations) Padding(padding: const EdgeInsets.only(top: 8), child: const Muted('В этом телефоне выключена анимация — снег стоит на месте.', size: 13)),
              if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: errC(c)))),
              const SizedBox(height: 8),
              Row(children: [
                SheetBack(() => Navigator.pop(context)),
                const Spacer(),
                TextButton(onPressed: () => _save(sp: 70, n: 40, br: 100), child: const Tx('Как утверждено')),
              ]),
            ]);
          },
        ),
      );
}
