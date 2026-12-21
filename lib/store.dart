import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Хранение данных в телефоне: один JSON-файл, запись через временный файл.
class Store extends ChangeNotifier {
  AppData data = AppData();
  late Directory dir;
  bool loaded = false;

  File get _file => File('${dir.path}/kassa.json');
  Directory get photos => Directory('${dir.path}/photos');

  Future<void> load() async {
    dir = await getApplicationDocumentsDirectory();
    if (await _file.exists()) {
      try {
        data = AppData.fromJson(jsonDecode(await _file.readAsString()) as Map);
      } catch (_) {
        // Повреждённый файл не затираем: откладываем копию.
        await _file.copy('${dir.path}/kassa-broken-${DateTime.now().millisecondsSinceEpoch}.json');
        data = AppData();
      }
    }
    if (data.people.isEmpty) data.people = defaultPeople();
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final tmp = File('${dir.path}/kassa.json.tmp');
    await tmp.writeAsString(jsonEncode(data.toJson()), flush: true);
    await tmp.rename(_file.path);
  }

  Future<void> commit() async {
    notifyListeners();
    await _save();
  }

  static String hashPin(String pin) => sha256.convert(utf8.encode('kassa:$pin')).toString();
  bool checkPin(String pin) => data.pin == hashPin(pin);
  Future<void> setPin(String pin) async {
    data.pin = hashPin(pin);
    await commit();
  }

  String newId() => 'o${DateTime.now().microsecondsSinceEpoch}';

  Future<void> addOp(Op o, {String? photoTmp}) async {
    if (photoTmp != null) {
      await photos.create(recursive: true);
      final dst = '${photos.path}/${o.id}.jpg';
      await File(photoTmp).copy(dst);
      o.photo = dst;
    }
    data.ops.add(o);
    await commit();
  }

  Future<void> cancelOp(Op o, String reason) async {
    o.st = 'cancelled';
    o.log.add([DateTime.now().millisecondsSinceEpoch, 'Отменил Мердан: $reason']);
    await commit();
  }

  Future<void> addRecount(Map<String, double> fact) async {
    final calc = data.balance();
    data.rc.add(Recount(DateTime.now().millisecondsSinceEpoch, fact, calc));
    await commit();
  }

  /// Первый ввод: сколько сейчас лежит в сейфе.
  Future<void> start(Map<String, double> fact) async {
    final t = DateTime.now().millisecondsSinceEpoch;
    data.ops.add(Op(
      id: newId(),
      t: t,
      by: 'merdan',
      who: 'merdan',
      type: T.open,
      amt: fact.entries.where((e) => e.value.abs() > 0.004).map((e) => Amt(e.key, e.value)).toList(),
      note: 'После пересчёта сейфа',
      log: [
        [t, 'Записал: Мердан']
      ],
    ));
    data.rc.add(Recount(t, fact, Map.of(fact)));
    await commit();
  }

  Future<void> addPerson(String n, String r) async {
    data.people.add(Person(id: 'u${DateTime.now().millisecondsSinceEpoch}', n: n, r: r, lim: {'USD': 300, 'TMT': 3000}));
    await commit();
  }

  Future<void> setPersonSt(Person p, String st) async {
    p.st = st;
    await commit();
  }

  /// Сброс тестовых данных: операции, пересчёты, фото. PIN и люди остаются.
  Future<void> resetTest() async {
    data.ops.clear();
    data.rc.clear();
    if (await photos.exists()) await photos.delete(recursive: true);
    await commit();
  }
}

final store = Store();
