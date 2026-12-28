import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/ui/common.dart';

// Маленький телефон и крупный шрифт: плитки растут по тексту, ничего не обрезается и не переполняется.
void main() {
  Widget tile(String t, String h) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all()),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(width: 38, height: 38),
          const SizedBox(height: 14),
          Text(t, style: const TextStyle(fontSize: 17)),
          Text(h, key: ValueKey(h), style: const TextStyle(fontSize: 12.5, height: 1.25)),
        ]),
      );

  for (final size in [const Size(320, 568), const Size(360, 640), const Size(412, 915)]) {
    for (final scale in [1.0, 1.25]) {
      testWidgets('плитки «Касса»: экран ${size.width.toInt()}×${size.height.toInt()}, шрифт ×$scale', (t) async {
        t.view.physicalSize = size * 2;
        t.view.devicePixelRatio = 2;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: TileGrid(minHeight: 118, children: [
                  tile('В кассу', 'выручка, от CEO, возврат долга'),
                  tile('Из кассы', 'расходы, зарплата, на обмен'),
                  tile('Обмен', 'у доллариста по курсу'),
                  tile('Займ в кассу', 'взяли в долг для сейфа'),
                ]),
              ),
            ),
          ),
        ));
        expect(t.takeException(), isNull);
        // Подпись видна целиком: её нижний край внутри плитки, а плитки ряда одной высоты.
        final hint = t.getRect(find.byKey(const ValueKey('выручка, от CEO, возврат долга')));
        final row = t.getRect(find.byType(IntrinsicHeight).first);
        expect(hint.bottom, lessThanOrEqualTo(row.bottom));
      });
    }
  }
}
