import '../i18n.dart';
import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';
import 'op_form.dart';

// Диктофон: когда нет времени на поля. Голос остаётся только в телефоне автора.

const kClipMax = 15; // секунд на одну запись
const kClipsMax = 5; // записей на одно событие

Color draftC(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFFB9A3FF) : const Color(0xFF6A4CC8);

/// Открыть диктофон: новый черновик или ещё запись к существующему.
Future<void> openVoice(BuildContext context, {Op? to}) => sheet(context, (c) => VoiceSheet(to: to));

class VoiceSheet extends StatefulWidget {
  final Op? to;
  const VoiceSheet({super.key, this.to});
  @override
  State<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<VoiceSheet> {
  final rec = AudioRecorder();
  final a = TextEditingController();
  final clips = <String>[];
  final secs = <int>[];
  Timer? _t;
  bool on = false, saving = false;
  int sec = 0;
  String type = T.take, cur = 'TMT', err = '';

  int get have => (widget.to == null ? 0 : (store.data.clips[widget.to!.id]?.length ?? 0)) + clips.length;

  @override
  void dispose() {
    _t?.cancel();
    rec.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (on) return _stop();
    if (have >= kClipsMax) return setState(() => err = txf('Не больше {0} записей на одно событие', [kClipsMax]));
    try {
      if (!await rec.hasPermission()) return setState(() => err = 'Разрешите приложению микрофон в настройках телефона');
      final d = await getTemporaryDirectory();
      final path = '${d.path}/rec_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1), path: path);
      setState(() {
        on = true;
        sec = 0;
        err = '';
      });
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => sec++);
        if (sec >= kClipMax) _stop();
      });
    } catch (e) {
      setState(() => err = 'Не удалось включить запись');
    }
  }

  Future<void> _stop() async {
    _t?.cancel();
    final p = await rec.stop();
    if (!mounted) return;
    setState(() {
      on = false;
      if (p != null && sec > 0) {
        clips.add(p);
        secs.add(sec);
      }
    });
  }

  Future<void> _save() async {
    if (on) await _stop();
    if (clips.isEmpty) return setState(() => err = 'Сначала сделайте запись');
    setState(() => saving = true);
    final nav = Navigator.of(context), m = ScaffoldMessenger.of(context);
    if (widget.to != null) {
      await store.addClips(widget.to!, clips);
      nav.pop();
      m.showSnackBar(const SnackBar(content: Tx('Запись добавлена'), behavior: SnackBarBehavior.floating));
      return;
    }
    final n = parseNum(a.text) ?? 0;
    if (n <= 0) {
      setState(() {
        saving = false;
        err = 'Введите сумму';
      });
      return;
    }
    await store.addDraft(type, Amt(cur, type == T.take ? -n : n), clips);
    nav.pop();
    m.showSnackBar(const SnackBar(content: Tx('Сумма ушла на подтверждение как «не оформлено». Дооформите, когда будет время'), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    final add = widget.to != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(child: Tx(add ? 'Ещё запись' : 'Диктофон', style: const TextStyle(fontSize: 22))),
        Muted(txf('записи {0} из {1}', [have, kClipsMax]), size: 13),
      ]),
      const SizedBox(height: 12),
      Center(child: Text('0:${two(sec)}', style: TextStyle(fontSize: 28, fontWeight: kThin))),
      Center(child: Muted('/ 0:$kClipMax', size: 13)),
      const SizedBox(height: 10),
      Center(
        child: SizedBox(
          width: 72,
          height: 72,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero, side: BorderSide(color: on ? errC(context) : lineC(context), width: 1.5)),
            onPressed: _toggle,
            child: on ? Icon(Icons.crop_square_rounded, size: 30, color: errC(context)) : Icon(Icons.mic_none_rounded, size: 32, color: accent(context)),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Center(child: Muted(on ? 'идёт запись · нажмите, чтобы остановить' : 'нажмите и говорите', size: 13)),
      const SizedBox(height: 8),
      for (var i = 0; i < clips.length; i++)
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
          child: Row(children: [
            ClipButton(clips[i], secs[i]),
            Expanded(child: Tx(txf('Запись {0}', [i + 1]))),
            IconButton(
              tooltip: tx('Убрать'),
              onPressed: () => setState(() {
                clips.removeAt(i);
                secs.removeAt(i);
              }),
              icon: Icon(Icons.close, size: 18, color: muted(context)),
            ),
          ]),
        ),
      if (!add) ...[
        Chips(opts: const [T.take, T.put], value: type, label: (k) => k == T.take ? tx('Из кассы') : tx('В кассу'), onSel: (v) => setState(() => type = v)),
        const FieldLabel('Сумма'),
        TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: const InputDecoration(hintText: '0')),
        Chips(opts: const ['TMT', 'USD'], value: cur, label: cl, onSel: (v) => setState(() => cur = v)),
      ],
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(err, style: TextStyle(color: errC(context)))),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), foregroundColor: Theme.of(context).colorScheme.onSurface),
        onPressed: saving ? null : _save,
        icon: Icon(Icons.send_outlined, size: 20, color: accent(context)),
        label: Tx(add ? 'Сохранить запись' : 'Отправить', style: const TextStyle(fontSize: 16)),
      ),
      if (!add) const Padding(padding: EdgeInsets.only(top: 6), child: Center(child: Muted('уйдёт как «не оформлено» · цель и чек — потом', size: 12))),
    ]);
  }
}

/// Контурный треугольник play (без заливки).
class PlayOutline extends StatelessWidget {
  final Color color;
  final double size;
  const PlayOutline(this.color, {super.key, this.size = 18});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size), painter: _PlayPainter(color));
}

class _PlayPainter extends CustomPainter {
  final Color color;
  _PlayPainter(this.color);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(s.width * 0.28, s.height * 0.17)
      ..lineTo(s.width * 0.83, s.height * 0.5)
      ..lineTo(s.width * 0.28, s.height * 0.83)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_PlayPainter o) => o.color != color;
}

/// Кнопка прослушивания одной записи.
class ClipButton extends StatefulWidget {
  final String path;
  final int? sec;
  const ClipButton(this.path, [this.sec, Key? key]) : super(key: key);
  @override
  State<ClipButton> createState() => _ClipButtonState();
}

class _ClipButtonState extends State<ClipButton> {
  final pl = AudioPlayer();
  bool playing = false;
  StreamSubscription<void>? _done;

  @override
  void initState() {
    super.initState();
    _done = pl.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = false);
    });
  }

  @override
  void dispose() {
    _done?.cancel();
    pl.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    if (playing) {
      await pl.stop();
      setState(() => playing = false);
      return;
    }
    if (!File(widget.path).existsSync()) return;
    await pl.play(DeviceFileSource(widget.path));
    setState(() => playing = true);
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: _tap,
        style: TextButton.styleFrom(foregroundColor: muted(context)),
        icon: playing ? Icon(Icons.crop_square_rounded, size: 18, color: errC(context)) : PlayOutline(accent(context)),
        label: Tx(widget.sec == null ? 'запись' : '0:${two(widget.sec!)}'),
      );
}

/// Черновик у автора: прослушать, добавить запись, дооформить.
class DraftCard extends StatelessWidget {
  final Op o;
  const DraftCard(this.o, {super.key});
  @override
  Widget build(BuildContext context) {
    final cl = store.data.clips[o.id] ?? [];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        border: Border(left: BorderSide(color: draftC(context), width: 3), top: BorderSide(color: lineC(context)), right: BorderSide(color: lineC(context)), bottom: BorderSide(color: lineC(context))),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Tx(store.data.title(o), style: TextStyle(fontWeight: kMid))), Muted(when(o.t), size: 13)]),
        const SizedBox(height: 4),
        ...amtTexts(context, o, size: 24),
        if (cl.isNotEmpty) ...[const SizedBox(height: 8), Wrap(spacing: 8, runSpacing: 8, children: [for (final p in cl) ClipButton(p)])],
        if (cl.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Записи остались на другом телефоне', size: 13)),
        if (o.remind) Padding(padding: const EdgeInsets.only(top: 8), child: Tx('Напомнили: нужно дооформить', style: TextStyle(color: warnC(context)))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: () => openOpForm(context, type: o.type, who: o.who, draft: o), child: const Tx('Дооформить')),
          if (cl.length < kClipsMax) OutlinedButton(onPressed: () => openVoice(context, to: o), child: const Tx('+ запись')),
          TextButton(
            onPressed: () async {
              final why = await askReason(context, 'Отменить черновик?', 'Сумма уйдёт из остатка, черновик останется в журнале с пометкой «отменил автор».');
              if (why != null) await store.cancelMine(o, why);
            },
            child: Tx('Отменить', style: TextStyle(color: errC(context))),
          ),
        ]),
      ]),
    );
  }
}

/// Большая кнопка диктофона на главной.
class MicCard extends StatelessWidget {
  const MicCard({super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => openVoice(context),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Container(width: 52, height: 52, decoration: BoxDecoration(color: accent(context), shape: BoxShape.circle), child: Icon(Icons.mic_none_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 28)),
            const SizedBox(width: 14),
            const Expanded(child: TwoLine('Диктофон', 'Нет времени на поля: наговорите и введите сумму')),
          ]),
        ),
      );
}
