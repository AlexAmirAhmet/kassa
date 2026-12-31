import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'i18n.dart';
import 'models.dart';
import 'store.dart';
import 'sync.dart';

// Тренажёр в демо-комнате (утверждено 28.12): задания по ролям на настоящих экранах.
// Задание — текст словами; человек делает его обычными кнопками Vault; после записи тренажёр
// сравнивает данные с тем, что было при старте задания, и говорит «Верно» или где ошибка.
// Всё в демо-копии; на сервер уходит только итог (для администратора).

/// Что проверяет задание, когда что-то записано: null — к заданию не относится (ждём дальше),
/// пустой список — верно, иначе — список ошибок простыми словами.
typedef TrainCheck = List<String>? Function(TrainCtx c);

class TrainTask {
  final String id, role, title, text, hint;
  final void Function(AppData d, String me)? setup;
  final TrainCheck? check;
  // Вопрос с вариантами (для того, что не записывается: чтение главной, режим проверки, коннектор…)
  final String? question;
  final List<String> options;
  final int answer;
  final String explain;
  const TrainTask(this.id, this.role, this.title, this.text, this.hint, {this.setup, this.check, this.question, this.options = const [], this.answer = 0, this.explain = ''});
  bool get quiz => question != null;
}

/// Что изменилось с начала задания.
class TrainCtx {
  final AppData d;
  final String me;
  final Map<String, String> base; // id записи → JSON при старте
  final Set<String> baseTickets, basePeople;
  final int baseRc, baseXls;
  final String baseCfg, baseHand;
  final Set<String> events; // ответы «сервера» в демо: /api/invite, /api/arch/put …
  TrainCtx(this.d, this.me, this.base, this.baseTickets, this.basePeople, this.baseRc, this.baseXls, this.baseCfg, this.baseHand, this.events);

  /// Новые записи, сделанные человеком (без подготовленных тренажёром и без автоматических сторно).
  List<Op> get fresh => d.ops.where((o) => !base.containsKey(o.id) && !o.id.startsWith('tr_') && o.rev == null).toList();
  bool changed(String id) {
    final o = d.op(id);
    return o != null && base[id] != jsonEncode(o.toJson());
  }

  Op? op(String id) => d.op(id);
  double amt(Op o, String c) => o.amt.where((x) => x.c == c).fold(0.0, (s, x) => s + x.a);
  String cur(String c) => c == 'USD' ? r'$' : 'ман';
}

List<String> _sum(TrainCtx c, Op o, String cur, double want) {
  final e = <String>[];
  final have = c.amt(o, cur);
  if ((have - want).abs() > 0.01) {
    final other = o.amt.where((x) => x.c != cur).isNotEmpty;
    e.add(other && have == 0 ? txf('Валюта: в задании {0}', [tx(c.cur(cur))]) : txf('Сумма: в задании {0} {1}', [fmtNum(want.abs()), tx(c.cur(cur))]));
  }
  return e;
}

/// Первая новая запись, подходящая под фильтр; если новые записи есть, но не подходят — первая из них (чтобы сказать, что не так).
Op? _pick(TrainCtx c, bool Function(Op) f) {
  final n = c.fresh;
  if (n.isEmpty) return null;
  return n.where(f).firstOrNull ?? n.first;
}

String _what(Op o) {
  if (o.type == T.take) {
    if (o.pur == 'Расход компании') return o.lent ? '«Расходы компании» (занял у коллеги)' : '«Расходы компании»';
    if (o.pur == 'Подотчёт') return '«Расходы компании» → «Чек потом»';
    if (o.pur == 'Личное') return '«Себе»';
    if (o.pur == 'Обмен') return '«На обмен»';
    return '«Из кассы»';
  }
  return T.names[o.type] ?? o.type;
}

String _need(String pur) => switch (pur) {
      'Расход компании' => '«Из кассы» → «Расходы компании»',
      'Подотчёт' => '«Расходы компании» → «Чек потом»',
      'Обмен' => '«Из кассы» → «На обмен»',
      _ => '«Из кассы» → «Себе»',
    };

TrainCheck _take(String pur, String cur, double a, {bool? lent, bool note = false, bool otherWho = false}) => (c) {
      final o = _pick(c, (o) => o.type == T.take && o.pur == pur);
      if (o == null) return null;
      final e = <String>[];
      if (o.type != T.take) return [o.amt.any((x) => x.a > 0) ? 'Деньги ушли из сейфа — нужен раздел «Из кассы»' : txf('Выбрано {0}, а здесь подходит {1}', [tx(_what(o)), tx(_need(pur))])];
      if (o.pur != pur) {
        if (pur == 'Расход компании' && o.pur == 'Подотчёт') return ['Чек есть — нужно «Чек сейчас»'];
        if (pur == 'Подотчёт' && o.pur == 'Расход компании') return ['Чека ещё нет — нужно «Чек потом»'];
        return [txf('Выбрано {0}, а здесь подходит {1}', [tx(_what(o)), tx(_need(pur))])];
      }
      e.addAll(_sum(c, o, cur, a));
      if (lent == true && !o.lent) e.add('Из сейфа не брали: «Откуда деньги» → «Занял у коллеги»');
      if (lent == false && o.lent) e.add('Деньги взяли из сейфа: «Откуда деньги» → «Из сейфа»');
      if (note && o.note.trim().isEmpty && o.items.isEmpty) e.add('Контекст: напишите, на что ушли деньги');
      if (otherWho && o.who == c.me) e.add('Запись за другого человека: вверху «Записываю за» → «Другого человека»');
      return e;
    };

Op _mk(String id, String who, String type, List<Amt> a, {String? pur, String st = 'ok', String note = '', String? by, int ago = 3600 * 1000}) =>
    Op(id: id, t: DateTime.now().millisecondsSinceEpoch - ago, by: by ?? who, who: who, type: type, pur: pur, amt: a, st: st, note: note, log: [
      [DateTime.now().millisecondsSinceEpoch - ago, 'Подготовлено тренажёром']
    ]);

/// Карточка человека одной строкой: заметить любую правку.
String _pk(Person p) => [p.id, p.n, p.r, p.rights, p.st, p.ml, p.mlFrom].join('|');

String _other(AppData d, String me) => d.people.where((p) => p.id != me && p.st == 'on').map((p) => p.id).firstOrNull ?? me;

List<TrainTask> trainTasks(String role, AppData d, String me) {
  final ml = d.hasMl(me);
  switch (role) {
    case 'employee':
      return [
        TrainTask('e1', role, 'Бензин для машины компании', 'Вам выдали из сейфа 200 ман на бензин для машины компании, чек есть сразу. Запишите.', '«Записать» → «Из кассы» → «Расходы компании» → «Чек сейчас», откуда деньги — «Из сейфа».',
            check: _take('Расход компании', 'TMT', -200, lent: false, note: true)),
        TrainTask('e2', role, ml ? 'Себе в счёт лимита' : 'Себе в долг', ml ? 'Вы берёте себе из сейфа 500 ман в счёт месячного лимита. Запишите.' : 'Вы берёте из сейфа 500 ман себе в долг. Запишите.', '«Записать» → «Из кассы» → «Себе».',
            check: _take('Личное', 'TMT', -500)),
        TrainTask('e3', role, 'Вернул свой долг', 'Вы брали в долг 50 \$ и сегодня положили их в сейф. Запишите.', 'Деньги пришли в сейф: «Записать» → «В кассу» → «Возвращаю свой долг».', check: (c) {
          final o = _pick(c, (o) => o.type == T.ret);
          if (o == null) return null;
          if (o.type != T.ret) return [o.amt.any((x) => x.a < 0) ? 'Деньги пришли в сейф — нужен раздел «В кассу»' : txf('Выбрано {0}, а здесь подходит {1}', [tx(_what(o)), tx('«Возвращаю свой долг»')])];
          return _sum(c, o, 'USD', 50);
        }),
        TrainTask('e4', role, 'Чек принесу потом', 'Взяли из сейфа 300 ман на запчасти, чек принесёте завтра. Запишите.', '«Из кассы» → «Расходы компании» → «Чек потом»: сумма висит на вас, пока не отчитаетесь чеком.',
            check: _take('Подотчёт', 'TMT', -300, note: true)),
        TrainTask('e5', role, 'Сейф закрыт, занял у коллеги', 'Сейф был закрыт. Коллега (любой из списка) дал вам 150 ман на мойку машины компании, чек есть. Запишите.', 'Из сейфа не брали: «Расходы компании» → «Откуда деньги» → «Занял у коллеги» → впишите, у кого.',
            check: _take('Расход компании', 'TMT', -150, lent: true, note: true)),
        TrainTask('e6', role, 'Вернул остаток', 'Вчера взяли 300 ман на запчасти, по чеку потратили 260. Остаток 40 ман положили в сейф. Запишите.', '«Записать» → «В кассу» → «Остаток с работы» → выберите вчерашний расход.',
            setup: (d, me) => d.ops.add(_mk('tr_e6', me, T.take, [const Amt('TMT', -300)], pur: 'Расход компании', note: 'запчасти', ago: 26 * 3600 * 1000)..items = [Item('запчасти', 260)]),
            check: (c) {
              final o = _pick(c, (o) => o.retOf == 'tr_e6');
              if (o == null) return null;
              if (o.retOf != 'tr_e6') return ['Нужно «В кассу» → «Остаток с работы» и выбрать вчерашний расход на запчасти'];
              return _sum(c, o, 'TMT', 40);
            }),
        TrainTask('e7', role, ml ? 'Месячный лимит' : 'Зарплата', ml ? 'Возьмите себе из сейфа 1 000 ман в счёт месячного лимита. Посмотрите, что станет с балансом.' : 'Получите из сейфа зарплату за этот месяц: 1 000 ман. Запишите.',
            ml ? '«Из кассы» → «Себе»: вверху виден лимит и баланс, под суммой — что будет после записи.' : '«Записать» → «Из кассы» → «Зарплата».', check: (c) {
          final o = _pick(c, (o) => ml ? (o.type == T.take && o.pur == 'Личное') : o.type == T.sal);
          if (o == null) return null;
          if (ml ? !(o.type == T.take && o.pur == 'Личное') : o.type != T.sal) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx(ml ? '«Из кассы» → «Себе»' : '«Из кассы» → «Зарплата»')])];
          return _sum(c, o, 'TMT', -1000);
        }),
        TrainTask('e8', role, 'Взял на обмен', 'Вы берёте из сейфа 100 \$, чтобы поменять на манаты у доллариста. Запишите.', '«Из кассы» → «На обмен».', check: _take('Обмен', 'USD', -100)),
        TrainTask('e9', role, 'Принёс с обмена', 'Утром вы брали 100 \$ на обмен. Поменяли по 18 и положили в сейф 1 800 ман. Запишите.', '«В кассу» → «С обмена» → выберите утреннюю запись «на обмен».',
            setup: (d, me) => d.ops.add(_mk('tr_e9', me, T.take, [const Amt('USD', -100)], pur: 'Обмен')), check: (c) {
          final o = _pick(c, (o) => o.xOf == 'tr_e9');
          if (o == null) return null;
          if (o.xOf != 'tr_e9') return ['Нужно «В кассу» → «С обмена» и выбрать утреннюю запись «на обмен»'];
          return _sum(c, o, 'TMT', 1800);
        }),
        TrainTask('e10', role, 'Для другого', 'CEO попросил взять из сейфа 200 ман для него, без возврата. Запишите.', '«Из кассы» → «Для другого» → CEO.', check: (c) {
          final o = _pick(c, (o) => o.type == T.ceo || (o.via != null && o.via != o.who));
          if (o == null) return null;
          if (!(o.type == T.ceo || (o.via != null && o.via != o.who))) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«Из кассы» → «Для другого»')])];
          return _sum(c, o, 'TMT', -200);
        }),
        TrainTask('e11', role, '«Подтверждаю: получил»', 'Коллега взял из сейфа 100 ман для вас. На главной появилась карточка — подтвердите, что деньги у вас.', 'Главная → карточка «… взял для вас» → «Подтверждаю: получил».',
            setup: (d, me) {
              final o = _mk('tr_e11', me, T.take, [const Amt('TMT', -100)], pur: 'Личное', by: _other(d, me));
              o.via = _other(d, me);
              d.ops.add(o);
            },
            check: (c) => c.changed('tr_e11') ? (c.op('tr_e11')!.ack ? [] : ['Нужно нажать «Подтверждаю: получил»']) : null),
        TrainTask('e12', role, 'Дооформить запись с диктофона', 'Вы надиктовали «бензин 100 манат», запись лежит в «Не оформлено». Дооформите её: расход компании, 100 ман.', 'Главная → «Не оформлено» → «Дооформить».',
            setup: (d, me) => d.ops.add(_mk('tr_e12', me, T.take, [], st: 'draft', note: 'диктофон: бензин 100 манат', ago: 600 * 1000)),
            check: (c) {
              if (!c.changed('tr_e12')) return null;
              final o = c.op('tr_e12')!;
              if (o.st == 'draft') return null;
              final e = <String>[];
              if (o.pur != 'Расход компании') e.add('Это расход компании: «Расходы компании»');
              e.addAll(_sum(c, o, 'TMT', -100));
              return e;
            }),
        TrainTask('e13', role, 'Ответ на «На уточнение»', 'Менеджер вернул вашу запись «На уточнение»: «На что 300 ман?». Ответьте: 300 ман на шины для Паджеро.', '«Мои заявки» → запись «на уточнении» → «Исправить» → комментарий → отправить.',
            setup: (d, me) => d.ops.add(_mk('tr_e13', me, T.take, [const Amt('TMT', -300)], pur: 'Расход компании', st: 'query')..q = 'На что 300 ман?'),
            check: (c) => c.changed('tr_e13') && c.op('tr_e13')!.st != 'query' ? (c.op('tr_e13')!.st == 'pend' ? [] : ['Ответ отправляется кнопкой — запись снова уходит на подтверждение']) : null),
        TrainTask('e14', role, '«Просьба исправить»', 'Вчера вы записали «себе в долг 200 ман», а брали 20. Попросите менеджера исправить.', 'Откройте запись → «Исправить ошибку» → напишите, что не так → «Отправить».',
            setup: (d, me) => d.ops.add(_mk('tr_e14', me, T.take, [const Amt('TMT', -200)], pur: 'Личное', ago: 26 * 3600 * 1000)),
            check: (c) => c.changed('tr_e14') ? ((c.op('tr_e14')!.fixReq ?? '').trim().isNotEmpty ? [] : ['Напишите, что не так: «брал 20, а не 200»']) : null),
        TrainTask('e15', role, 'Обращение к администратору', 'В приложении что-то непонятно. Напишите администратору обращение.', '«Ещё» → «Обращение к администратору».',
            check: (c) => c.d.tickets.any((t) => !c.baseTickets.contains(t.id)) ? [] : null),
        TrainTask('e16', role, 'Займ у коллеги: имя руками', 'Сейф был закрыт. Знакомая по имени Айлар (её нет в Vault) дала вам 1 000 ман на зарплату. Запишите.', '«Из кассы» → «Зарплата» → «Откуда деньги» → «Занял у коллеги» → впишите имя.', check: (c) {
          final o = _pick(c, (o) => o.lent);
          if (o == null) return null;
          if (!o.lent) return ['Деньги дала не касса: «Откуда деньги» → «Занял у коллеги»'];
          final e = _sum(c, o, 'TMT', -1000);
          if (!const {'айлар', 'aylar', 'aýlar'}.contains(c.d.lenderOf(o).trim().toLowerCase())) e.add('Впишите имя того, кто дал: Айлар');
          return e;
        }),
        const TrainTask('e17', 'employee', 'Займ у коллеги и касса', '', '', question: 'Вы заняли у коллеги, потому что сейф был закрыт. Что будет в кассе?', options: [
          'Ничего: займ попадёт в «Займы у коллег», сейф не меняется',
          'Сейф сразу уменьшится на эту сумму',
          'Сумма станет вашим личным долгом сейфу',
        ], explain: 'Займ у коллеги идёт отдельно от кассы — в раздел «Займы у коллег». Касса изменится, только когда менеджер отдаст долг из сейфа: «Вернул из сейфа».'),
      ];
    case 'treasurer':
      return [
        TrainTask('m1', role, 'Выручка', 'Принесли выручку мойки 1 200 ман. Запишите.', 'Главная → «В кассу» → «Выручка».', check: (c) {
          final o = _pick(c, (o) => o.type == T.put && o.src == 'Выручка');
          if (o == null) return null;
          if (!(o.type == T.put && o.src == 'Выручка')) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«В кассу» → «Выручка»')])];
          return _sum(c, o, 'TMT', 1200);
        }),
        TrainTask('m2', role, 'От CEO', 'CEO положил в сейф 5 000 ман. Запишите.', '«В кассу» → «От CEO».', check: (c) {
          final o = _pick(c, (o) => o.type == T.ceo && o.dir == 'in');
          if (o == null) return null;
          if (!(o.type == T.ceo && o.dir == 'in')) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«В кассу» → «От CEO»')])];
          return _sum(c, o, 'TMT', 5000);
        }),
        TrainTask('m3', role, 'Возврат долга сотрудника', 'Сотрудник вернул свой долг 50 \$. Запишите за него.', '«В кассу» → «Возврат долга» → выберите человека.', check: (c) {
          final o = _pick(c, (o) => o.type == T.ret);
          if (o == null) return null;
          if (o.type != T.ret) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«В кассу» → «Возврат долга»')])];
          final e = _sum(c, o, 'USD', 50);
          if (o.who == c.me) e.add('Это долг сотрудника: выберите его, а не себя');
          return e;
        }),
        TrainTask('m4', role, 'Расход компании', 'Вы сами выдали 400 ман на запчасти для Паджеро, чек есть. Запишите.', '«Из кассы» → «Расходы компании».', check: _take('Расход компании', 'TMT', -400, lent: false, note: true)),
        TrainTask('m5', role, 'Зарплата', 'Выдайте сотруднику зарплату за этот месяц: 2 000 ман.', '«Из кассы» → «Зарплата» → выберите человека.', check: (c) {
          final o = _pick(c, (o) => o.type == T.sal);
          if (o == null) return null;
          if (o.type != T.sal) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«Из кассы» → «Зарплата»')])];
          return _sum(c, o, 'TMT', -2000);
        }),
        TrainTask('m6', role, 'Записываю за другого', 'Сотрудник взял 150 ман на бензин для машины компании, но у него нет телефона. Запишите за него.', '«Из кассы» → «Расходы компании» → вверху «Записываю за» → «Другого человека».',
            check: _take('Расход компании', 'TMT', -150, otherWho: true)),
        TrainTask('m7', role, 'Обмен у доллариста', 'Поменяли 100 \$ у доллариста по 18 — получили 1 800 ман. Запишите.', 'Главная → «Обмен».', check: (c) {
          final o = _pick(c, (o) => o.type == T.exch);
          if (o == null) return null;
          if (o.type != T.exch) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«Обмен»')])];
          return [..._sum(c, o, 'USD', -100), ..._sum(c, o, 'TMT', 1800)];
        }),
        TrainTask('m8', role, 'Курс дня', 'Сегодня у доллариста 18,5. Поставьте курс дня.', 'Главная → «курс дня» → новый курс.', check: (c) {
          if (jsonEncode(c.d.cfg) == c.baseCfg) return null;
          final v = ((c.d.cfg['rates'] as Map?)?['TMT'] as Map?)?['v'];
          return v is num && (v - 18.5).abs() < 0.001 ? [] : ['Курс в задании: 18,5'];
        }),
        TrainTask('m9', role, 'Займ в кассу', 'Ахмет дал в долг сейфу 1 000 \$. Запишите займ.', 'Главная → «Займ в кассу» → «Новый займ».', check: (c) {
          final o = _pick(c, (o) => o.type == T.loan);
          if (o == null) return null;
          if (o.type != T.loan) return [txf('Выбрано {0} — здесь нужно {1}', [tx(_what(o)), tx('«Займ в кассу»')])];
          return _sum(c, o, 'USD', 1000);
        }),
        TrainTask('m10', role, 'Возврат займа', 'Верните Ахмету 500 \$ по его займу.', 'Главная → «Займ в кассу» → займ Ахмета → «Вернуть часть».',
            setup: (d, me) => d.ops.add(_mk('tr_m10', me, T.loan, [const Amt('USD', 1000)], st: 'self')..lender = 'Ахмет'), check: (c) {
          final o = _pick(c, (o) => o.loanOf == 'tr_m10');
          if (o == null) return null;
          if (o.loanOf != 'tr_m10') return ['Нужно «Займ в кассу» → займ Ахмета → «Вернуть»'];
          return _sum(c, o, 'USD', -500);
        }),
        TrainTask('m11', role, 'Подтвердить заявку', 'Сотрудник взял 150 ман на мойку и ждёт подтверждения. Вы выдали эти деньги — подтвердите.', '«Заявки» → заявка → «Подтвердить».',
            setup: (d, me) => d.ops.add(_mk('tr_m11', _other(d, me), T.take, [const Amt('TMT', -150)], pur: 'Расход компании', st: 'pend', note: 'мойка')),
            check: (c) => c.changed('tr_m11') ? (c.op('tr_m11')!.st == 'ok' ? [] : ['Деньги выдали вы — нужно подтвердить, а не отправлять на уточнение']) : null),
        TrainTask('m12', role, 'На уточнение', 'Сотрудник записал 300 ман без объяснения. Спросите, на что.', '«Заявки» → заявка → «На уточнение» → вопрос.',
            setup: (d, me) => d.ops.add(_mk('tr_m12', _other(d, me), T.take, [const Amt('TMT', -300)], pur: 'Расход компании', st: 'pend')),
            check: (c) => c.changed('tr_m12') ? (c.op('tr_m12')!.st == 'query' ? [] : ['Нужно «На уточнение» и вопрос: «На что 300 ман?»']) : null),
        TrainTask('m13', role, 'Напомнить оформить', 'У сотрудника висит неоформленная запись с диктофона. Напомните ему.', '«Заявки» → «Не оформлено» → «Напомнить».',
            setup: (d, me) => d.ops.add(_mk('tr_m13', _other(d, me), T.take, [], st: 'draft', note: 'диктофон: мойка 50')),
            check: (c) => c.changed('tr_m13') ? (c.op('tr_m13')!.remind ? [] : ['Нужно «Напомнить»']) : null),
        TrainTask('m14', role, 'Исправить сумму', 'Вчера записали расход 500 ман, а было 50. Исправьте сумму.', 'Журнал → запись → «Исправить ошибку» → «Исправить данные».',
            setup: (d, me) => d.ops.add(_mk('tr_m14', me, T.take, [const Amt('TMT', -500)], pur: 'Расход компании', st: 'self', note: 'кран', ago: 26 * 3600 * 1000)),
            check: (c) {
              final o = c.op('tr_m14')!;
              if (o.fixedBy == null) return null;
              final n = c.op(o.fixedBy!);
              if (n == null || n.rev != null) return ['Это не «Операции не было», а исправление суммы: «Исправить данные»'];
              return _sum(c, n, 'TMT', -50);
            }),
        TrainTask('m15', role, '«Операции не было»', 'Расход 200 ман записали дважды. Уберите лишнюю запись.', 'Журнал → лишняя запись → «Исправить ошибку» → «Операции не было».',
            setup: (d, me) => d.ops.add(_mk('tr_m15', me, T.take, [const Amt('TMT', -200)], pur: 'Расход компании', st: 'self', note: 'мойка (дубль)', ago: 2 * 3600 * 1000)),
            check: (c) {
              final o = c.op('tr_m15')!;
              if (o.fixedBy == null) return null;
              return c.op(o.fixedBy!)?.rev != null ? [] : ['Запись была лишней — нужно «Операции не было», а не исправление'];
            }),
        TrainTask('m16', role, 'Пересчёт сейфа', 'Вечер. Пересчитайте сейф и запишите, сколько в нём на самом деле.', '«Ещё» → «Пересчёт сейфа».',
            check: (c) => c.d.rc.length > c.baseRc ? [] : null),
        TrainTask('m17', role, 'Excel', 'Сделайте Excel за эту неделю.', '«Ещё» → «Отчёты Excel» → даты → «Собрать Excel».', check: (c) => c.d.xls.length > c.baseXls ? [] : null),
        TrainTask('m18', role, 'Передать должность', 'Вы уходите в отпуск. Передайте должность финансового менеджера на время.', '«Ещё» → «Передать должность».',
            check: (c) => jsonEncode(c.d.hand) != c.baseHand ? [] : null),
        TrainTask('m19', role, 'Займ у коллеги: вернул из сейфа', 'Сотрудник занимал 300 ман у Айлар. Вы отдали ей долг из сейфа. Запишите.', '«Ещё» → «Займы у коллег» → займ → «Вернул из сейфа».',
            setup: (d, me) => d.ops.add(_mk('tr_m19', _other(d, me), T.take, [const Amt('TMT', -300)], pur: 'Расход компании', note: 'мойка')
              ..cl = true
              ..lender = 'Айлар'),
            check: (c) {
              final l = c.op('tr_m19')!;
              if (l.clDone != null) return ['Деньги отдали из сейфа: «Вернул из сейфа», а не «Вернул сам»'];
              final r = _pick(c, (o) => o.loanOf == 'tr_m19');
              if (r == null) return null;
              if (r.loanOf != 'tr_m19') return ['Нужно «Займы у коллег» → займ → «Вернул из сейфа»'];
              return _sum(c, r, 'TMT', -300);
            }),
        TrainTask('m20', role, 'Займ у коллеги: вернул сам', 'Сотрудник занимал 200 ман у Айлар и сам отдал ей долг, не из сейфа. Закройте займ.', '«Ещё» → «Займы у коллег» → займ → «Вернул сам».',
            setup: (d, me) => d.ops.add(_mk('tr_m20', _other(d, me), T.take, [const Amt('TMT', -200)], pur: 'Расход компании', note: 'бензин')
              ..cl = true
              ..lender = 'Айлар'),
            check: (c) {
              if (c.fresh.any((o) => o.loanOf == 'tr_m20')) return ['Из сейфа ничего не брали — нужно «Вернул сам», касса не меняется'];
              return c.op('tr_m20')!.clDone != null ? [] : null;
            }),
      ];
    case 'ceo':
      return [
        const TrainTask('c1', 'ceo', '«Должны сейфу»', '', '', question: 'На главной: «Должны сейфу 49 \$». Что это значит?', options: [
          'Люди взяли из сейфа в долг или под отчёт и ещё не вернули',
          'Столько не хватает в сейфе по сравнению с записями',
          'Столько компания должна вам',
        ], explain: '«Должны сейфу» — долги людей: в долг или под отчёт. Нехватку показывает красная плашка, долг компании вам — строка «Компания должна вам».'),
        const TrainTask('c2', 'ceo', 'Красная плашка', '', '', question: 'На главной красная плашка «Манаты в минусе». Что делать?', options: [
          'Нажать на плашку, посмотреть запись и спросить менеджера',
          'Ничего, плашка исчезнет сама завтра',
          'Удалить запись, после которой ушло в минус',
        ], explain: 'Плашка показывает, после какой записи ушло в минус. Нажмите «Спросить менеджера»: скорее всего не записан приход или обмен. Плашка исчезнет, когда это запишут.'),
        const TrainTask('c3', 'ceo', '«Всё вместе в долларах»', '', '', question: 'Что значит большая сумма в круге на главной?', options: [
          'Всё, что в сейфе по записям, пересчитанное в доллары по курсу',
          'Только доллары в сейфе',
          'Сколько пересчитали руками сегодня',
        ], explain: 'В круге — все валюты по записям, пересчитанные в \$ по курсу. Отдельно ниже — когда сейф пересчитывали руками.'),
        TrainTask('c4', 'ceo', 'Утвердить нового человека', 'Менеджер добавил нового сотрудника «Тренажёр Новый». Утвердите его.', '«Ещё» → «Новые люди» → «Утвердить».',
            setup: (d, me) => d.people.add(Person(id: 'tr_c4', n: 'Тренажёр Новый', st: 'wait')),
            check: (c) => c.d.person('tr_c4')?.st == 'wait' ? null : (c.d.person('tr_c4')?.st == 'on' ? [] : ['Нужно «Утвердить», а не «Отклонить»'])),
        TrainTask('c5', 'ceo', 'Месячный лимит', 'Поставьте любому сотруднику месячный лимит 750 \$ со следующего месяца.', '«Ещё» → «Месячные лимиты» → человек → сумма, месяц → «Сохранить».', check: (c) {
          final p = c.d.people.where((p) => p.ml != null && !c.basePeople.contains(_pk(p))).firstOrNull;
          if (p == null) return null;
          return (p.ml! - 750).abs() < 0.01 ? [] : [txf('Сумма в задании: {0}', ['750 \$'])];
        }),
        TrainTask('c6', 'ceo', 'Учётный курс', 'Поставьте учётный курс 18.', '«Ещё» → «Учётный курс».', check: (c) {
          if (jsonEncode(c.d.cfg) == c.baseCfg) return null;
          return (c.d.acctRate()?.v ?? 0) == 18 ? [] : ['Курс в задании: 18'];
        }),
        const TrainTask('c7', 'ceo', 'Отчёты Excel', '', '', question: 'Где CEO смотрит отчёты Excel?', options: [
          '«Отчёты» → «Архив Excel»: готовые и утверждённые менеджером',
          'CEO сам собирает Excel за любые даты',
          'Excel приходит только на почту',
        ], explain: 'Excel собирает и утверждает финансовый менеджер (и автоотчёты), CEO открывает готовые: «Отчёты» → «Архив Excel».'),
        const TrainTask('c8', 'ceo', 'Исправления, ждущие CEO', '', '', question: 'Менеджер исправляет запись, которая уже вошла в утверждённый отчёт. Что будет?', options: [
          'Исправление ждёт вашего «да» и до этого не меняет учёт',
          'Исправление сразу меняет учёт',
          'Исправить такую запись нельзя',
        ], explain: 'Записи из утверждённых отчётов исправляются только с «да» CEO: до этого на главной CEO висит плашка «Исправление после отчёта · ждёт вашего «да»».'),
      ];
    default: // admin
      return [
        TrainTask('a1', 'admin', 'Права и должность', 'Людей добавляет финансовый менеджер, а права и должности — вы. Поменяйте должность любого сотрудника, например на «Водитель».', '«Ещё» → «Права доступа» → человек → «Должность» → «Сохранить».',
            check: (c) => c.d.people.any((p) => !p.id.startsWith('tr_') && !c.basePeople.contains(_pk(p))) ? [] : null),
        TrainTask('a2', 'admin', 'Пригласить по ссылке', 'Пригласите любого сотрудника по ссылке.', '«Ещё» → «Права доступа» → человек → «Пригласить по ссылке».', check: (c) => c.events.contains('/api/invite') ? [] : null),
        TrainTask('a3', 'admin', 'Ответить на обращение', 'Сотрудник прислал обращение «Не вижу кнопку обмена». Ответьте.', '«Обращения» → обращение → ответ → «В работу» или «Решено».',
            setup: (d, me) => d.tickets.add(Ticket(id: 'tr_a3', t: DateTime.now().millisecondsSinceEpoch - 3600000, who: _other(d, me), topic: 'Вопрос', text: 'Не вижу кнопку обмена')),
            check: (c) {
              final t = c.d.tickets.where((t) => t.id == 'tr_a3').firstOrNull;
              return t == null || t.st == 'Отправлено' ? null : [];
            }),
        TrainTask('a7', 'admin', 'Зимняя тема', 'Включите снег у всех и сделайте его чуть медленнее, чем сейчас.', '«Ещё» → «Зимняя тема» → выключатель → ползунок «Скорость» влево.', check: (c) {
          final o = c.d.cfg['snow'] is Map ? c.d.cfg['snow'] as Map : const {};
          if (jsonEncode(c.d.cfg) == c.baseCfg) return null;
          final before = (jsonDecode(c.baseCfg) as Map)['snow'] as Map? ?? const {};
          final e = <String>[];
          if (o['on'] != true) e.add('Снег не включён: выключатель «Снег идёт у всех»');
          if (((o['sp'] as num?) ?? 70) >= ((before['sp'] as num?) ?? 70)) e.add('Скорость не уменьшилась: ползунок «Скорость» влево');
          return e;
        }),
        const TrainTask('a4', 'admin', 'Режим проверки', '', '', question: 'Вы открыли аккаунт сотрудника кнопкой «↩ Имя». Что будет, если нажать «Записать»?', options: [
          'Появится «Это не ваша территория», ничего не уйдёт',
          'Запись уйдёт от имени сотрудника',
          'Запись уйдёт от вашего имени',
        ], explain: 'Режим проверки — только смотреть. Любая запись останавливается окном «Это не ваша территория», сервер её тоже отклонит.'),
        const TrainTask('a5', 'admin', 'Копия базы и сброс', '', '', question: 'Перед сбросом учёта что нужно сделать обязательно?', options: [
          'Скачать копию базы и ввести слово СБРОС',
          'Ничего, сброс можно отменить',
          'Попросить менеджера пересчитать сейф',
        ], explain: 'Сброс удаляет весь учёт без возврата. Сначала — «Скачать копию базы», потом галочка и слово СБРОС.'),
        const TrainTask('a6', 'admin', 'Коннектор для Claude', '', '', question: 'Что может коннектор Vault в Claude?', options: [
          'Только читать учёт: сводку, журнал, людей, обращения',
          'Записывать операции вместо менеджера',
          'Менять курс и лимиты',
        ], explain: 'Коннектор только читает. Выключатель — «Ещё» → «Коннектор для Claude».'),
      ];
  }
}

/// Состояние тренажёра: какое задание идёт, что пройдено.
class Trainer extends ChangeNotifier {
  TrainTask? cur;
  TrainCtx? _ctx;
  final Set<String> _events = {};
  final Map<String, bool> res = {}; // id задания → прошёл (true) / ошибался (false)
  List<String>? verdict; // последний результат: [] — верно
  String role = 'employee';

  List<TrainTask> get tasks => trainTasks(role, store.data, store.me);

  /// Начать задание: подготовить данные в демо-копии и запомнить «как было».
  void start(TrainTask t) {
    final d = store.data, me = store.me;
    d.ops.removeWhere((o) => o.id.startsWith('tr_'));
    d.people.removeWhere((p) => p.id.startsWith('tr_'));
    d.tickets.removeWhere((x) => x.id.startsWith('tr_'));
    t.setup?.call(d, me);
    _events.clear();
    _ctx = TrainCtx(
      d,
      me,
      {for (final o in d.ops) o.id: jsonEncode(o.toJson())},
      {for (final x in d.tickets) x.id},
      {for (final p in d.people) _pk(p)},
      d.rc.length,
      d.xls.length,
      jsonEncode(d.cfg),
      jsonEncode(d.hand),
      _events,
    );
    cur = t;
    verdict = null;
    store.touch();
    notifyListeners();
  }

  void stop() {
    cur = null;
    _ctx = null;
    verdict = null;
    notifyListeners();
  }

  /// После каждой записи в демо: относится ли к заданию и верно ли.
  void onWrite(String ev) {
    final t = cur, c = _ctx;
    if (t == null || c == null || t.check == null || verdict != null) return;
    if (ev.startsWith('/api/')) _events.add(ev);
    final r = t.check!(c);
    if (r == null) return;
    verdict = r;
    if (r.isEmpty) {
      res[t.id] = true;
    } else {
      res.putIfAbsent(t.id, () => false);
    }
    report(t.id, r.isEmpty);
    notifyListeners();
  }

  /// Ответ на вопрос с вариантами.
  bool answer(TrainTask t, int i) {
    final ok = i == t.answer;
    if (ok) {
      res[t.id] = true;
    } else {
      res.putIfAbsent(t.id, () => false);
    }
    report(t.id, ok);
    notifyListeners();
    return ok;
  }

  /// Итог для администратора: единственное, что из демо уходит на сервер.
  Future<void> report(String id, bool ok) async {
    try {
      if (store.sync.token != null) await apiPost('/api/trainer', {'task': id, 'ok': ok, 'role': role}, token: store.sync.token);
    } catch (_) {}
  }

  int get passed => tasks.where((t) => res[t.id] == true).length;
}

final trainer = Trainer();
