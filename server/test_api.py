#!/usr/bin/env python3
"""Проверка прав сервера: запускает сервер во временной папке и гоняет сценарии."""
import base64
import json
import os
import shutil
import ssl
import subprocess
import sys
import tempfile
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
API = os.path.join(HERE, 'kassa_api.py')
PORT = '18499'
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE
fails = 0


def call(path, body, tok=None):
    data = json.dumps(body).encode()
    req = urllib.request.Request(f'https://localhost:{PORT}{path}', data=data, method='POST')
    req.add_header('Content-Type', 'application/json')
    if tok:
        req.add_header('Authorization', 'Bearer ' + tok)
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=10) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b'{}')


def sqlite_db(d):
    import sqlite3
    return sqlite3.connect(os.path.join(d, 'kassa.db'))


def outs_all(sh):
    return [r for r in sh['Из кассы'][1:] if r and r[0] != 'Итого']


def check(name, cond):
    global fails
    print(('OK   ' if cond else 'FAIL ') + name)
    if not cond:
        fails += 1


def main():
    d = tempfile.mkdtemp()
    env = dict(os.environ, KASSA_DATA=d, KASSA_PORT=PORT)
    os.makedirs(os.path.join(d, 'tls'))
    subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-keyout', os.path.join(d, 'tls', 'key.pem'),
                    '-out', os.path.join(d, 'tls', 'cert.pem'), '-subj', '/CN=localhost'], check=True, capture_output=True)
    codes = {}
    for login, role in [('fm', 'treasurer'), ('emp', 'employee'), ('boss', 'ceo'), ('adm', 'admin')]:
        out = subprocess.run([sys.executable, API, 'adduser', login, login, role, login], env=env, capture_output=True, text=True, check=True).stdout
        codes[login] = out.split()[-1]
    srv = subprocess.Popen([sys.executable, API, 'serve'], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        time.sleep(1.5)
        tok = {k: call('/api/login', {'login': k, 'pin': v})[1].get('token') for k, v in codes.items()}
        check('все вошли', all(tok.values()))
        people = [{'kind': 'person', 'id': p, 'body': {'id': p, 'n': p, 'r': '', 'st': 'on'}} for p in codes]
        call('/api/sync', {'since': 0, 'docs': people}, tok['adm'])  # людей заводит администратор
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': p, 'body': {'id': p, 'st': 'on'}} for p in codes]}, tok['boss'])  # CEO утверждает

        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'a1', 'body': {'id': 'a1', 'who': 'emp', 'st': 'ok', 'amt': []}}]}, tok['emp'])
        a1 = [x for x in r['docs'] if x['id'] == 'a1']
        check('сотрудник: своя заявка принята как «ждёт»', a1 and a1[0]['body']['st'] == 'pend')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'v1', 'body': {'id': 'v1', 'who': 'emp2', 'amt': []}}]}, tok['emp'])
        check('сотрудник: чужую операцию записать нельзя', {'kind': 'op', 'id': 'v1'} in r['rejected'])

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'a1', 'body': {'id': 'a1', 'who': 'emp', 'st': 'ok', 'amt': []}},
                                                 {'kind': 'op', 'id': 'm1', 'body': {'id': 'm1', 'who': 'fm', 'st': 'self', 'amt': []}}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'a1', 'body': {'id': 'a1', 'who': 'emp', 'st': 'pend', 'amt': [{'c': 'USD', 'a': -999}]}}]}, tok['emp'])
        back = [x for x in r['docs'] if x['id'] == 'a1']
        check('сотрудник: подтверждённую менять нельзя, вернулась серверная', back and back[-1]['body']['st'] == 'ok' and back[-1]['body']['amt'] == [])
        check('сотрудник видит только свои операции', all(x['body'].get('who') == 'emp' for x in r['docs'] if x['kind'] == 'op'))
        # Связь: свои контакты правит сам, чужие — нет; онлайн видят все.
        cn = [{'t': 'tel', 'v': '+99361000000', 'pin': True}, {'t': 'wa', 'v': '1', 'pin': True}, {'t': 'bad', 'v': 'x'}]
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'Хакер', 'rights': 'admin', 'cn': cn}}]}, tok['emp'])
        me_ = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'emp']
        check('связь: свои контакты сотрудник правит сам', me_ and len(me_[-1].get('cn', [])) == 2 and me_[-1]['n'] == 'emp' and me_[-1].get('rights') != 'admin')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'boss', 'body': {'id': 'boss', 'n': 'boss', 'cn': cn}}]}, tok['emp'])
        check('связь: чужие контакты сотрудник не меняет', {'kind': 'person', 'id': 'boss'} in r['rejected'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'boss', 'body': {'id': 'boss', 'n': 'boss', 'st': 'on', 'rights': 'ceo', 'cn': cn[:1]}}]}, tok['adm'])
        bb = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'boss']
        check('связь: администратор вносит номера', bb and bb[-1].get('cn') == cn[:1])
        # старая копия карточки (без отметки времени контактов) не затирает новые номера
        cn2 = [{'t': 'tel', 'v': '+99361000001', 'pin': True}, {'t': 'tel', 'v': '+99362000002', 'pin': True}]
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'boss', 'body': {'id': 'boss', 'n': 'boss', 'st': 'on', 'rights': 'ceo', 'cn': cn2, 'cnT': 5000}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'boss', 'body': {'id': 'boss', 'n': 'boss', 'st': 'on', 'rights': 'ceo', 'cn': cn2[:1]}}]}, tok['adm'])
        bb = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'boss']
        check('связь: старая копия карточки не затирает второй номер', bb and len(bb[-1].get('cn', [])) == 2)
        # Связь: личная записная книжка — своя у каждого, другие её не видят.
        book = {'id': 'emp', 't': 100, 'm': {'boss': [{'t': 'tel', 'v': '+99365000000', 'pin': True}, {'t': 'bad'}]}}
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'pcn', 'id': 'emp', 'body': book}]}, tok['emp'])
        mine = [x['body'] for x in r['docs'] if x['kind'] == 'pcn']
        check('связь: своя записная книжка сохраняется', mine and mine[-1]['m']['boss'] == [{'t': 'tel', 'v': '+99365000000', 'pin': True}])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'pcn', 'id': 'emp', 'body': dict(book, t=200)}]}, tok['fm'])
        check('связь: чужую записную книжку записать нельзя', {'kind': 'pcn', 'id': 'emp'} in r['rejected'])
        check('связь: чужую записную книжку не видно даже менеджеру', not [x for x in r['docs'] if x['kind'] == 'pcn' and x['body'].get('id') == 'emp'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'pcn', 'id': 'emp', 'body': dict(book, t=50, m={})}]}, tok['emp'])
        mine = [x['body'] for x in r['docs'] if x['kind'] == 'pcn']
        check('связь: старая копия книжки не затирает новую', mine and mine[-1]['t'] == 100 and 'boss' in mine[-1]['m'])
        # Займ в кассу: записывает только финансовый менеджер.
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'L0', 'body': {'id': 'L0', 'type': 'loan', 'who': 'emp', 'st': 'pend', 'lender': 'X', 'amt': [{'c': 'USD', 'a': 100}]}}]}, tok['emp'])
        check('займ: сотрудник записать не может', {'kind': 'op', 'id': 'L0'} in r['rejected'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'L1', 'body': {'id': 'L1', 'type': 'loan', 'who': 'fm', 'st': 'self', 'lender': 'Ахмет', 'amt': [{'c': 'USD', 'a': 2000}]}}]}, tok['fm'])
        check('займ: финансовый менеджер записывает', {'kind': 'op', 'id': 'L1'} not in r['rejected'] and any(x['id'] == 'L1' for x in r['docs']))
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'L1', 'body': {'id': 'L1', 'st': 'cancelled'}}]}, tok['boss'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['fm'])
        l1 = [x['body'] for x in r['docs'] if x['id'] == 'L1']
        check('займ: CEO не меняет запись займа', l1 and l1[-1]['st'] == 'self')
        st, r = call('/api/online', {}, tok['emp'])
        check('связь: онлайн видят все', st == 200 and 'boss' in r.get('on', []) and 'emp' not in r.get('on', []))

        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['boss'])
        check('CEO видит все операции', len([x for x in r['docs'] if x['kind'] == 'op']) == 3)

        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'report', 'id': 'r1', 'body': {'id': 'r1', 'st': 'Отправлен'}}]}, tok['emp'])
        check('сотрудник: отчёт CEO записать нельзя', {'kind': 'report', 'id': 'r1'} in r['rejected'])
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'report', 'id': 'r1', 'body': {'id': 'r1', 'st': 'Отправлен', 'c': 'x'}}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'report', 'id': 'r1', 'body': {'id': 'r1', 'st': 'Прочитан', 'c': 'подменил', 'rt': 5}}]}, tok['boss'])
        rep = [x for x in r['docs'] if x['id'] == 'r1'][-1]['body']
        check('CEO отмечает прочитанным, но текст не меняет', rep['st'] == 'Прочитан' and rep['c'] == 'x')

        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new0', 'body': {'id': 'new0', 'n': 'Н', 'st': 'on', 'rights': 'ceo', 'lim': {'USD': 9}}}]}, tok['fm'])
        n0 = [x for x in r['docs'] if x['id'] == 'new0'][-1]['body']
        check('финменеджер добавляет человека — всегда «Сотрудник», без лимита', n0['rights'] == 'employee' and 'lim' not in n0 and n0['st'] == 'on')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new0', 'body': dict(n0, n='Нурлан', r='Мойщик', rights='admin')}]}, tok['fm'])
        n0 = [x for x in r['docs'] if x['id'] == 'new0'][-1]['body']
        check('финменеджер меняет имя и должность, но не права', n0['n'] == 'Нурлан' and n0['r'] == 'Мойщик' and n0['rights'] == 'employee')
        st, r = call('/api/invite', {'person': 'new0', 'login': 'nurlan'}, tok['fm'])
        check('финменеджер приглашает сотрудника', st == 200 and r.get('invite'))
        st, _ = call('/api/invite', {'person': 'boss', 'login': 'bossx'}, tok['fm'])
        check('финменеджер не приглашает CEO', st == 403)
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new0', 'body': dict(n0, sal={'c': 'TMT', 'a': 5000})}]}, tok['boss'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new0', 'body': dict(n0, sal={'c': 'TMT', 'a': 99999})}]}, tok['fm'])
        n0 = [x for x in r['docs'] if x['id'] == 'new0'][-1]['body']
        check('оклад ставит CEO, финменеджер не меняет', n0.get('sal') == {'c': 'TMT', 'a': 5000.0})
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new1', 'body': {'id': 'new1', 'n': 'Новый', 'st': 'on', 'rights': 'employee'}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        nw = [x for x in r['docs'] if x['id'] == 'new1'][-1]['body']
        check('администратор добавляет человека — сразу активен (утверждение CEO выключено)', nw['st'] == 'on')
        st, r = call('/api/users', {}, tok['adm'])
        me = [x for x in r['users'] if x['login'] == 'adm'][0]
        check('администратор видит, кто когда был на связи', me.get('ago') is not None and me['ago'] < 60)
        st, r = call('/api/users', {}, tok['boss'])
        check('CEO время связи не видит', all('ago' not in x for x in r['users']))
        st, r = call('/api/adduser', {'person': 'new1', 'login': 'New1'}, tok['adm'])
        check('администратор выдаёт вход', st == 200 and len(r.get('code', '')) == 6)
        st2, r2 = call('/api/login', {'login': 'new1', 'pin': r['code']})
        check('добавленный администратором входит сразу', st2 == 200)
        st3, _ = call('/api/adduser', {'person': 'new1', 'login': 'x'}, tok['fm'])
        check('финменеджер вход выдать не может', st3 == 403)
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new1', 'body': {'id': 'new1', 'st': 'on', 'lim': {'USD': 100}}}]}, tok['boss'])
        st4, r4 = call('/api/login', {'login': 'new1', 'pin': r['code']})
        check('после утверждения вход открыт', st4 == 200)

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'r': 'Должность', 'st': 'on', 'rights': 'treasurer'}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        check('права от администратора сразу меняют роль', r['user']['role'] == 'treasurer')
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'st': 'on', 'rights': 'employee'}}]}, tok['adm'])

        img = base64.b64encode(b'\xff\xd8 test jpeg').decode()
        st, _ = call('/api/photo/put', {'id': 'a1', 'data': img}, tok['emp'])
        check('сотрудник загружает фото к своей операции', st == 200)
        st, r = call('/api/photo/get', {'id': 'a1'}, tok['fm'])
        check('финменеджер видит фото', st == 200 and r['data'] == img)
        st, _ = call('/api/photo/get', {'id': 'm1'}, tok['emp'])
        check('сотрудник не видит чужое фото', st == 403)
        st, _ = call('/api/photo/get', {'id': '../etc'}, tok['fm'])
        check('путь к фото не выходит из папки', st == 400)

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'ticket', 'id': 't1', 'body': {'id': 't1', 'who': 'emp', 'st': 'Решено', 'text': 'вопрос'}}]}, tok['emp'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        t1 = [x for x in r['docs'] if x['id'] == 't1'][-1]['body']
        check('обращение приходит администратору со статусом «Отправлено»', t1['st'] == 'Отправлено')
        def call_as(path, body, as_):
            data = json.dumps(body).encode()
            req = urllib.request.Request(f'https://localhost:{PORT}{path}', data=data, method='POST')
            req.add_header('Authorization', 'Bearer ' + tok['adm'])
            req.add_header('X-As', as_)
            with urllib.request.urlopen(req, context=ctx, timeout=10) as r:
                return json.loads(r.read())
        r = call_as('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'x9', 'body': {'id': 'x9', 'who': 'emp', 'amt': []}}]}, 'emp')
        check('режим проверки: администратор как сотрудник', r['user']['role'] == 'employee' and r['user']['person'] == 'emp')
        check('режим проверки: запись не принята (только просмотр)', r['accepted'] == 0 and {'kind': 'op', 'id': 'x9'} in r['rejected'])
        check('режим проверки: видно только то, что видит сотрудник', all(x['body'].get('who') == 'emp' for x in r['docs'] if x['kind'] == 'op'))
        r = call_as('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'o_emp', 'body': {'id': 'o_emp', 'who': 'emp', 'st': 'cancelled', 'amt': []}}]}, 'fm')
        check('режим проверки: как финменеджер — подтвердить/отменить нельзя', r['accepted'] == 0 and r['user']['role'] == 'treasurer')
        for path, body in (('/api/photo/put', {'id': 'zz', 'data': img}), ('/api/xls/make', {'s': 1, 'e': 2}), ('/api/push/reg', {'token': 'abc'})):
            try:
                rr = call_as(path, body, 'fm')
                ok = rr.get('ok') is False
            except urllib.error.HTTPError as e:
                ok = e.code == 403
            check('режим проверки: ' + path + ' закрыт', ok)
        req = urllib.request.Request(f'https://localhost:{PORT}/api/sync', data=b'{}', method='POST')
        req.add_header('Authorization', 'Bearer ' + tok['emp2'] if 'emp2' in tok else 'Bearer ' + tok['fm'])
        req.add_header('X-As', 'boss')
        with urllib.request.urlopen(req, context=ctx, timeout=10) as rr:
            check('не администратору режим проверки недоступен', json.loads(rr.read())['user']['role'] == 'treasurer')



        # автор отменяет свою неподтверждённую заявку
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'c1', 'body': {'id': 'c1', 'who': 'emp', 'type': 'take', 'st': 'pend', 'amt': [{'c': 'USD', 'a': -5}]}}]}, tok['emp'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'c1', 'body': {'id': 'c1', 'who': 'emp', 'st': 'cancelled', 'why': 'ошибся', 'amt': [{'c': 'USD', 'a': -999}]}}]}, tok['emp'])
        c1 = [x for x in r['docs'] if x['id'] == 'c1'][-1]['body']
        check('автор отменил свою заявку, сумма не подменена', c1['st'] == 'cancelled' and c1['amt'][0]['a'] == -5 and 'ошибся' in c1['log'][-1][1])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'o_emp', 'body': {'id': 'o_emp', 'who': 'emp', 'st': 'cancelled'}}]}, tok['emp'])
        check('подтверждённую автор не отменит', {'kind': 'op', 'id': 'o_emp'} in r['rejected'] or [x for x in r['docs'] if x['id'] == 'o_emp'][-1]['body']['st'] != 'cancelled')
        # взял для другого
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'f1', 'body': {'id': 'f1', 'who': 'emp2', 'via': 'emp', 'type': 'take', 'pur': 'Личное', 'st': 'pend', 'ack': True, 'amt': [{'c': 'USD', 'a': -10}]}}]}, tok['emp'])
        f1 = [x for x in r['docs'] if x['id'] == 'f1']
        check('взял для другого: запись принята, видна взявшему', f1 and f1[-1]['body']['who'] == 'emp2')
        check('отметку «получил» взявший поставить не может', f1 and not f1[-1]['body'].get('ack'))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'f2', 'body': {'id': 'f2', 'who': 'emp2', 'via': 'fm', 'amt': []}}]}, tok['emp'])
        check('нельзя записать «через» другого человека', {'kind': 'op', 'id': 'f2'} in r['rejected'])
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'f3', 'body': {'id': 'f3', 'who': 'emp', 'via': 'fm', 'type': 'take', 'pur': 'Личное', 'st': 'ok', 'amt': [{'c': 'USD', 'a': -20}]}}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'f3', 'body': {'id': 'f3', 'who': 'emp', 'via': 'fm', 'st': 'pend', 'ack': True, 'amt': [{'c': 'USD', 'a': -1}]}}]}, tok['emp'])
        f3 = [x for x in r['docs'] if x['id'] == 'f3'][-1]['body']
        check('получатель подтвердил «получил», сумма и статус не меняются', f3['ack'] and f3['st'] == 'ok' and f3['amt'][0]['a'] == -20)
        # диктофон: «не оформлено»
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'dr1', 'body': {'id': 'dr1', 'who': 'emp', 'type': 'take', 'st': 'draft', 't': 5, 'amt': [{'c': 'USD', 'a': -50}]}}]}, tok['emp'])
        d1 = [x for x in r['docs'] if x['id'] == 'dr1'][-1]['body']
        check('сотрудник: голосовой черновик остаётся «не оформлено»', d1['st'] == 'draft')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'dr1', 'body': {**d1, 'st': 'ok'}}]}, tok['fm'])
        check('финменеджер не может подтвердить неоформленное', {'kind': 'op', 'id': 'dr1'} in r['rejected'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'dr1', 'body': {**d1, 'remind': True}}]}, tok['fm'])
        check('финменеджер может напомнить', r['accepted'] == 1)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'dr1', 'body': {**d1, 'note': 'чек', 'st': 'pend'}}]}, tok['emp'])
        d1 = [x for x in r['docs'] if x['id'] == 'dr1'][-1]['body']
        check('сотрудник дооформил — ждёт подтверждения', d1['st'] == 'pend')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'dr1', 'body': {**d1, 'st': 'draft'}}]}, tok['emp'])
        d1 = [x for x in r['docs'] if x['id'] == 'dr1'][-1]['body']
        check('обратно в черновик не вернуть', d1['st'] == 'pend')
        # отчёты Excel
        st, r = call('/api/xls/make', {'s': 1, 'e': 10**13}, tok['emp'])
        check('сотрудник Excel не собирает', st == 403)
        st, r = call('/api/xls/make', {'s': 1, 'e': 10**13}, tok['fm'])
        xid = r.get('id')
        st, r = call('/api/xls/get', {'id': xid}, tok['boss'])
        check('разовая выгрузка: CEO скачивает Excel', st == 200 and r['name'].endswith('.xlsx') and base64.b64decode(r['data'])[:2] == b'PK')
        st, r = call('/api/xls/get', {'id': xid}, tok['emp'])
        check('сотрудник Excel не скачивает', st == 403)
        import importlib.util
        spec = importlib.util.spec_from_file_location('k', API); k = importlib.util.module_from_spec(spec); spec.loader.exec_module(k)
        import sqlite3 as _sq
        with _sq.connect(os.path.join(d, 'kassa.db')) as cc:
            k.DATA = d
            k.make_due(cc)
            cc.commit()
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['fm'])
        waits = [x['body'] for x in r['docs'] if x['kind'] == 'xls' and x['body']['st'] == 'wait']
        check('автоотчёты появились «ждёт утверждения»', len(waits) >= 3)
        w0 = waits[0]
        st, r = call('/api/xls/get', {'id': w0['id']}, tok['fm'])
        check('до утверждения скачать нельзя', st == 404)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'xls', 'id': w0['id'], 'body': {**w0, 'st': 'ok', 'label': 'подмена'}}]}, tok['fm'])
        ok = [x for x in r['docs'] if x['id'] == w0['id']][-1]['body']
        check('финменеджер утвердил, название не подменить', ok['st'] == 'ok' and ok['label'] == w0['label'])
        st, r = call('/api/xls/get', {'id': w0['id']}, tok['boss'])
        check('после утверждения CEO скачивает', st == 200)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'xls', 'id': 'w9', 'body': {'id': 'w9', 'st': 'ok'}}]}, tok['fm'])
        check('свой отчёт в обход сервера не создать', {'kind': 'xls', 'id': 'w9'} in r['rejected'])
        # лимиты ставит только CEO
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'st': 'on', 'rights': 'employee', 'lim': {'USD': 99999}}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['boss'])
        e = [x for x in r['docs'] if x['id'] == 'emp'][-1]['body']
        check('администратор не меняет лимит', (e.get('lim') or {}).get('USD') != 99999)
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'st': 'on', 'lim': {'USD': 300}}}]}, tok['boss'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        e = [x for x in r['docs'] if x['id'] == 'emp'][-1]['body']
        check('CEO ставит лимит в долларах', e.get('lim') == {'USD': 300})
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new2', 'body': {'id': 'new2', 'n': 'Н2', 'st': 'on', 'rights': 'employee', 'lim': {'USD': 5}}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['boss'])
        n2 = [x for x in r['docs'] if x['id'] == 'new2'][-1]['body']
        check('новый человек от администратора: без лимита', not n2.get('lim'))
        # настройки (ручной курс)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'rates': {'RUB': {'v': 80, 't': 1}}}}]}, tok['fm'])
        check('финменеджер ставит ручной курс', r['accepted'] == 1)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'rates': {}}}]}, tok['emp'])
        check('сотрудник курс не меняет', {'kind': 'cfg', 'id': 'main'} in r['rejected'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'rates': {}, 'acct': {'v': 18, 't': 2}}}]}, tok['boss'])
        cf = [x['body'] for x in r['docs'] if x['kind'] == 'cfg'][-1]
        check('учётный курс задаёт CEO, остальное CEO не меняет', cf.get('acct', {}).get('v') == 18 and 'RUB' in cf.get('rates', {}))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {**cf, 'acct': {'v': 5, 't': 3}}}]}, tok['fm'])
        cf = [x['body'] for x in r['docs'] if x['kind'] == 'cfg'][-1]
        check('учётный курс менеджер не меняет', cf.get('acct', {}).get('v') == 18)
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['boss'])
        check('CEO видит ручной курс', any(x['kind'] == 'cfg' for x in r['docs']))
        # фото слишком большое
        big = base64.b64encode(b'x' * 700_000).decode()
        st, _ = call('/api/photo/put', {'id': 'a1', 'data': big}, tok['emp'])
        check('слишком большое фото: 413, телефон дожмёт', st == 413)

        # администратор добавляет без CEO; настройка «утверждает CEO»
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'nx1', 'body': {'id': 'nx1', 'n': 'Новый1', 'rights': 'employee'}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        check('админ добавил — сразу активен', [x for x in r['docs'] if x['id'] == 'nx1'][-1]['body']['st'] == 'on')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'ceoApprove': True}}]}, tok['fm'])
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'nx2', 'body': {'id': 'nx2', 'n': 'Новый2'}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        check('финменеджер не включит «утверждает CEO»', [x for x in r['docs'] if x['id'] == 'nx2'][-1]['body']['st'] == 'on')
        cfg = [x for x in r['docs'] if x['kind'] == 'cfg'][-1]['body']
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {**cfg, 'ceoApprove': True}}]}, tok['adm'])
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'nx3', 'body': {'id': 'nx3', 'n': 'Новый3'}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        check('включил админ — новый ждёт CEO', [x for x in r['docs'] if x['id'] == 'nx3'][-1]['body']['st'] == 'wait')
        # приглашение
        st, r = call('/api/invite', {'person': 'nx1', 'login': 'nx1'}, tok['emp'])
        check('сотрудник пригласить не может', st == 403)
        st, r = call('/api/invite', {'person': 'nx1', 'login': 'nx1'}, tok['adm'])
        inv = r.get('invite', '')
        check('приглашение выдано', st == 200 and len(inv) == 9)
        st, r = call('/api/invite/use', {'invite': inv, 'pin': '12345'}, None)
        check('свой код — только 6 цифр', st == 400)
        st, r = call('/api/invite/use', {'invite': inv.lower(), 'pin': '424242'}, None)
        check('вход по приглашению, свой код', st == 200 and r['user']['login'] == 'nx1')
        st, r = call('/api/login', {'login': 'nx1', 'pin': '424242'}, None)
        check('потом вход своим кодом', st == 200)
        st, r = call('/api/invite/use', {'invite': inv, 'pin': '111111'}, None)
        check('второй раз приглашение не работает', st == 403)
        st, r = call('/api/invite', {'person': 'nx1'}, tok['adm'])
        inv2 = r.get('invite')
        call('/api/invite', {'person': 'nx1', 'revoke': True}, tok['adm'])
        st, r = call('/api/invite/use', {'invite': inv2, 'pin': '111111'}, None)
        check('отозванное приглашение не работает', st == 403)
        # архив до Vault
        st, r = call('/api/arch/put', {'name': 'старый.xlsx', 'label': '2025 год', 'data': base64.b64encode(b'PK old').decode()}, tok['emp'])
        check('архив: сотрудник не загружает', st == 403)
        st, r = call('/api/arch/put', {'name': 'старый.xlsx', 'label': '2025 год', 'data': base64.b64encode(b'PK old').decode()}, tok['fm'])
        aid = r.get('id')
        st, r = call('/api/arch/get', {'id': aid}, tok['boss'])
        check('архив: CEO скачивает', st == 200 and base64.b64decode(r['data']) == b'PK old')
        st, r = call('/api/arch/del', {'id': aid}, tok['boss'])
        check('архив: CEO не удаляет', st == 403)
        st, r = call('/api/arch/del', {'id': aid}, tok['fm'])
        st2, r2 = call('/api/arch/get', {'id': aid}, tok['boss'])
        check('архив: автор удалил в течение суток', st == 200 and st2 == 404)
        # исправление подтверждённого: сторно
        def op(r, i):
            x = [d for d in r['docs'] if d['kind'] == 'op' and d['id'] == i]
            return x[-1]['body'] if x else None
        T0 = 1700000000000
        sync = lambda who, docs: call('/api/sync', {'since': 0, 'docs': docs}, tok[who])[1]
        sync('fm', [{'kind': 'op', 'id': 'f1', 'body': {'id': 'f1', 't': T0, 'who': 'emp', 'type': 'take', 'pur': 'Личное', 'st': 'ok', 'amt': [{'c': 'USD', 'a': -500}]}}])
        r = sync('emp', [{'kind': 'op', 'id': 'f1', 'body': {'id': 'f1', 't': T0, 'who': 'emp', 'type': 'take', 'st': 'ok', 'amt': [{'c': 'USD', 'a': -5}], 'fixReq': 'было 50'}}])
        b = op(r, 'f1')
        check('сторно: автор просит исправить, сумма не меняется', b and b.get('fixReq') == 'было 50' and b['amt'][0]['a'] == -500)
        r = sync('fm', [{'kind': 'op', 'id': 'f1', 'body': dict(b, amt=[{'c': 'USD', 'a': -1}], st='cancelled')}])
        check('сторно: подтверждённое напрямую не меняется даже финменеджером', op(r, 'f1')['amt'][0]['a'] == -500 and op(r, 'f1')['st'] == 'ok')
        r = sync('fm', [{'kind': 'op', 'id': 'f1n', 'body': {'id': 'f1n', 't': T0, 'who': 'emp', 'type': 'take', 'pur': 'Личное', 'st': 'ok', 'fixOf': 'f1', 'amt': [{'c': 'USD', 'a': -50}]}},
                        {'kind': 'op', 'id': 'f1s', 'body': {'id': 'f1s', 't': 1, 'who': 'x', 'type': 'take', 'st': 'ok', 'rev': 'f1', 'amt': [{'c': 'USD', 'a': 7}]}},
                        {'kind': 'op', 'id': 'f1', 'body': dict(b, fixedBy='f1n')}])
        s1 = op(r, 'f1s')
        check('сторно: обратная запись собрана сервером из исходной', s1 and s1['amt'] == [{'c': 'USD', 'a': 500}] and s1['who'] == 'emp' and s1['t'] == T0 and s1['st'] == 'ok')
        check('сторно: исходная помечена «исправлено», просьба снята', op(r, 'f1').get('fixedBy') == 'f1n' and 'fixReq' not in op(r, 'f1'))
        r = sync('fm', [{'kind': 'op', 'id': 'f1z', 'body': {'id': 'f1z', 't': T0, 'who': 'emp', 'type': 'take', 'st': 'ok', 'rev': 'f1', 'amt': []}}])
        check('сторно: второй раз ту же запись не исправить', {'kind': 'op', 'id': 'f1z'} in r['rejected'])
        # запись уже в отчёте CEO → ждёт «да» CEO, потом Excel версия 2
        T1 = 1710000000000
        sync('fm', [{'kind': 'op', 'id': 'g1', 'body': {'id': 'g1', 't': T1, 'who': 'emp', 'type': 'put', 'st': 'ok', 'amt': [{'c': 'USD', 'a': 300}]}},
                    {'kind': 'report', 'id': 'rp2', 'body': {'id': 'rp2', 'st': 'Отправлен', 's': T1 - 1000, 'e': T1 + 1000, 'per': 'тест'}}])
        st, r = call('/api/xls/make', {'s': T1 - 1000, 'e': T1 + 1000}, tok['fm'])
        with sqlite_db(d) as c:
            c.execute("UPDATE docs SET body=json_set(body,'$.kind','w') WHERE kind='xls' AND id=?", (r['id'],))
        xid = r['id']
        r = sync('fm', [{'kind': 'op', 'id': 'g1n', 'body': {'id': 'g1n', 't': T1, 'who': 'emp', 'type': 'put', 'st': 'ok', 'fixOf': 'g1', 'amt': [{'c': 'USD', 'a': 30}]}},
                        {'kind': 'op', 'id': 'g1s', 'body': {'id': 'g1s', 't': T1, 'who': 'emp', 'type': 'put', 'st': 'ok', 'rev': 'g1', 'amt': []}}])
        check('после отчёта: исправление ждёт CEO', op(r, 'g1n')['st'] == 'fixwait' and op(r, 'g1s')['st'] == 'fixwait')
        r = sync('fm', [{'kind': 'op', 'id': 'g1n', 'body': dict(op(r, 'g1n'), st='ok')}])
        check('после отчёта: финменеджер сам не утверждает', {'kind': 'op', 'id': 'g1n'} in r['rejected'])
        r = sync('emp', [{'kind': 'op', 'id': 'g1n', 'body': {'id': 'g1n', 'who': 'emp', 'st': 'pend', 'amt': []}}])
        check('после отчёта: автор не трогает', {'kind': 'op', 'id': 'g1n'} in r['rejected'])
        r = sync('boss', [{'kind': 'op', 'id': 'g1n', 'body': {'id': 'g1n', 'st': 'ok'}}])
        check('CEO «да»: обе записи вступили', op(r, 'g1n')['st'] == 'ok' and op(r, 'g1s')['st'] == 'ok' and op(r, 'g1s')['amt'] == [{'c': 'USD', 'a': -300}])
        xs = {x['id']: x['body'] for x in r['docs'] if x['kind'] == 'xls'}
        check('CEO «да»: Excel пересобран версией 2, старый остался', xs.get(xid + '-v2', {}).get('v') == 2 and xs.get(xid, {}).get('old') is True)
        st, r = call('/api/xls/get', {'id': xid + '-v2'}, tok['boss'])
        check('Excel версия 2 скачивается', st == 200)
        sync('fm', [{'kind': 'op', 'id': 'h1', 'body': {'id': 'h1', 't': T1, 'who': 'emp', 'type': 'put', 'st': 'ok', 'amt': [{'c': 'USD', 'a': 70}]}}])
        r = sync('fm', [{'kind': 'op', 'id': 'h1s', 'body': {'id': 'h1s', 't': T1, 'who': 'emp', 'type': 'put', 'st': 'ok', 'rev': 'h1', 'amt': []}},
                        {'kind': 'op', 'id': 'h1', 'body': {'id': 'h1', 't': T1, 'who': 'emp', 'type': 'put', 'st': 'ok', 'amt': [{'c': 'USD', 'a': 70}], 'fixedBy': 'h1s'}}])
        r = sync('boss', [{'kind': 'op', 'id': 'h1s', 'body': {'id': 'h1s', 'st': 'cancelled'}}])
        check('CEO «нет»: сторно отменено, исходная снова без пометки', op(r, 'h1s')['st'] == 'cancelled' and 'fixedBy' not in op(r, 'h1'))
        # замена менеджера: «Передать должность»
        def hand(who, body):
            return call('/api/sync', {'since': 0, 'docs': [{'kind': 'hand', 'id': 'main', 'body': body}]}, tok[who])[1]
        r = hand('emp', {'active': True, 'to': 'emp'})
        check('передать должность может только менеджер', {'kind': 'hand', 'id': 'main'} in r['rejected'])
        r = hand('fm', {'active': True, 'to': 'adm'})
        check('администратору должность не передаётся', {'kind': 'hand', 'id': 'main'} in r['rejected'])
        r = hand('fm', {'active': True, 'to': 'emp', 'until': '2000-01-01'})
        check('прошедшая дата не принимается', {'kind': 'hand', 'id': 'main'} in r['rejected'])
        r = hand('fm', {'active': True, 'to': 'emp', 'until': None, 'note': 'отпуск', 'from': 'boss'})
        h = [x for x in r['docs'] if x['kind'] == 'hand'][-1]['body']
        check('должность передана до отмены, «от кого» ставит сервер', h['active'] and h['from'] == 'fm' and h['to'] == 'emp' and h['until'] is None)
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['fm'])
        check('у передавшего права на паузе', r['user']['role'] == 'employee' and r['user'].get('paused'))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'dp1', 'body': {'id': 'dp1', 'who': 'emp', 'type': 'put', 'st': 'ok', 'amt': [{'c': 'USD', 'a': 5}]}}]}, tok['emp'])
        dp = [x for x in r['docs'] if x['id'] == 'dp1'][-1]['body']
        check('замещающий — менеджер, его действие помечено', r['user']['role'] == 'treasurer' and dp['st'] == 'ok' and dp.get('dep') == 'fm')
        r = hand('emp', {'active': True, 'to': 'boss'})
        check('замещающий не передаёт должность дальше', {'kind': 'hand', 'id': 'main'} in r['rejected'])
        r = hand('emp', {'active': False})
        check('вернуть должность замещающий не может', {'kind': 'hand', 'id': 'main'} in r['rejected'])
        r = hand('fm', {'active': False})
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['fm'])
        st2, r2 = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        check('должность вернулась: роли как были', r['user']['role'] == 'treasurer' and r2['user']['role'] == 'employee')
        # уведомления: адрес телефона и копия базы
        st, r = call('/api/push/reg', {'token': 'tok-fm', 'lang': 'ru'}, tok['fm'])
        check('адрес уведомлений записан', st == 200 and r['ok'])
        st, r = call('/api/backup/get', {}, tok['fm'])
        check('копия базы — только администратору', st == 403)
        st, r = call('/api/backup/get', {}, tok['adm'])
        check('копия базы скачивается администратором', st == 200 and base64.b64decode(r['data'])[:15] == b'SQLite format 3')
        # падения приложения и коннектор
        st, r = call('/api/crash', {'text': 'Flutter: test', 'build': '35'}, tok['emp'])
        check('падение приложения принято', st == 200 and r['ok'])
        st, r = call('/api/mcp', {}, tok['fm'])
        check('коннектор — только администратору', st == 403)
        st, r = call('/api/mcp', {'on': False}, tok['adm'])
        check('коннектор выключается', st == 200 and r['on'] is False and os.path.exists(os.path.join(d, 'mcp-state', 'off')))
        st, r = call('/api/mcp', {'on': True}, tok['adm'])
        check('коннектор включается', st == 200 and r['on'] is True)
        # демо-режим: сервер не принимает записи с пометкой X-Demo
        req = urllib.request.Request(f'https://localhost:{PORT}/api/reset', data=json.dumps({'word': 'СБРОС'}).encode(), method='POST')
        req.add_header('Authorization', 'Bearer ' + tok['adm'])
        req.add_header('X-Demo', '1')
        try:
            urllib.request.urlopen(req, context=ctx, timeout=10)
            demo_ok = False
        except urllib.error.HTTPError as e:
            demo_ok = e.code == 403
        check('демо: сброс с пометкой демо отклонён', demo_ok)
        # Частота обновлений: менеджер не может поменять, администратор может
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'upd': {'d': 3}}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'upd': {'d': 0}}}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        check('частота обновлений: ставит только администратор, видят все (и сотрудник)', st == 200 and (r.get('upd') or {}).get('d') == 3)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'upd': {'d': 3}, 'snow': {'on': True, 'sp': 70, 'n': 40, 'br': 100}}}]}, tok['adm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'cfg', 'id': 'main', 'body': {'id': 'main', 'snow': {'on': False}}}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        check('зимняя тема: включает только администратор, видят все', st == 200 and (r.get('snow') or {}).get('on') is True and r['snow'].get('n') == 40)
        # Тренажёр (сборка 41): итог задания принимается даже из демо, в учёт не попадает; список — только администратору.
        def demo_call(path, body, t):
            rq = urllib.request.Request(f'https://localhost:{PORT}{path}', data=json.dumps(body).encode(), method='POST')
            rq.add_header('Content-Type', 'application/json')
            rq.add_header('Authorization', 'Bearer ' + t)
            rq.add_header('X-Demo', '1')
            try:
                with urllib.request.urlopen(rq, context=ctx, timeout=10) as rr:
                    return rr.status, json.loads(rr.read())
            except urllib.error.HTTPError as e:
                return e.code, json.loads(e.read() or b'{}')
        st0, r0 = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        st, r = demo_call('/api/trainer', {'task': 'e1', 'ok': True, 'role': 'employee'}, tok['emp'])
        check('тренажёр: итог из демо принят', st == 200)
        st, r = demo_call('/api/trainer', {'task': 'e1; drop', 'ok': True, 'role': 'employee'}, tok['emp'])
        check('тренажёр: странное имя задания отклонено', st == 400)
        st, r = call('/api/trainer', {'list': True}, tok['emp'])
        check('тренажёр: список сотруднику не виден', st == 403)
        st, r = call('/api/trainer', {'list': True}, tok['adm'])
        check('тренажёр: администратор видит, кто прошёл', st == 200 and any(x['task'] == 'e1' and x['ok'] for x in r['rows']))
        st1, r1 = call('/api/sync', {'since': r0.get('seq', 0), 'docs': []}, tok['emp'])
        check('тренажёр: в учёте ничего не изменилось', st1 == 200 and not r1.get('docs'))
        # «Занял у коллеги» (сборка 38): сейф не меняется, «да, я дал» ставит только коллега.
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['fm'])
        b0 = r.get('bal') or {}
        lent = {'id': 'ln1', 't': 1, 'by': 'emp', 'who': 'emp', 'type': 'take', 'pur': 'Расход компании', 'st': 'pend', 'lentBy': 'fm', 'lentAck': True, 'amt': [{'c': 'TMT', 'a': -300}]}
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'ln1', 'body': lent}]}, tok['emp'])
        got = [x['body'] for x in r['docs'] if x['id'] == 'ln1']
        check('занял у коллеги: принято, «дал» сам себе не ставит', got and got[-1].get('lentBy') == 'fm' and not got[-1].get('lentAck'))
        check('занял у коллеги: остаток сейфа не изменился', (r.get('bal') or {}).get('TMT', 0) == b0.get('TMT', 0))
        # Займ у коллеги с именем руками (сборка 42)
        clm = {'id': 'cl1', 't': 1, 'by': 'emp', 'who': 'emp', 'type': 'sal', 'st': 'pend', 'cl': True, 'lender': '  Айлар  ', 'amt': [{'c': 'TMT', 'a': -1000}]}
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'cl1', 'body': clm}]}, tok['emp'])
        bal0 = r.get('bal')
        check('займ у коллеги: имя руками принято', st == 200 and not r.get('rejected'))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'cl2', 'body': dict(clm, id='cl2', lender='')}]}, tok['emp'])
        check('займ у коллеги: без имени — отклонено', st == 200 and r.get('rejected'))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'cl3', 'body': dict(clm, id='cl3', type='put', amt=[{'c': 'TMT', 'a': 100}])}]}, tok['emp'])
        check('займ у коллеги: в кассу — нельзя', st == 200 and r.get('rejected'))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'cl1', 'body': dict(clm, clDone=5)}]}, tok['emp'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'cl4', 'body': {'id': 'cl4', 't': 2, 'by': 'fm', 'who': 'fm', 'type': 'take', 'pur': 'Расход компании', 'st': 'self', 'cl': True, 'lender': 'Айлар', 'amt': [{'c': 'TMT', 'a': -200}]}}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'cl4', 'body': {'id': 'cl4', 't': 2, 'by': 'fm', 'who': 'fm', 'type': 'take', 'pur': 'Расход компании', 'st': 'self', 'cl': True, 'lender': 'Айлар', 'clDone': 77, 'amt': [{'c': 'TMT', 'a': -200}]}}]}, tok['fm'])
        docs_all = {x['id']: x['body'] for x in r.get('docs', []) if x['kind'] == 'op'}
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        mine = {x['id']: x['body'] for x in r.get('docs', []) if x['kind'] == 'op'}
        check('займ у коллеги: «Вернул сам» ставит финменеджер, сотрудник — нет', docs_all.get('cl4', {}).get('clDone') == 77 and not mine.get('cl1', {}).get('clDone'))
        bad = dict(lent, id='ln2', lentBy='emp')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'ln2', 'body': bad}]}, tok['emp'])
        check('занял у коллеги: у самого себя нельзя', {'kind': 'op', 'id': 'ln2'} in r['rejected'])
        bad = dict(lent, id='ln3', lentBy='nobody')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'ln3', 'body': bad}]}, tok['emp'])
        check('занял у коллеги: только у человека из списка', {'kind': 'op', 'id': 'ln3'} in r['rejected'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'ln1', 'body': dict(lent, lentAck=True)}]}, tok['fm'])
        got = [x['body'] for x in r['docs'] if x['id'] == 'ln1']
        check('занял у коллеги: коллега подтвердил «да, я дал»', got and got[-1].get('lentAck') is True)
        # Остаток ушёл в минус: сервер принимает запись (деньги уже выданы), помечает в журнале.
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['fm'])
        have = (r.get('bal') or {}).get('USD', 0)
        big = {'id': 'mn1', 't': 2, 'by': 'fm', 'who': 'fm', 'type': 'take', 'pur': 'Расход компании', 'st': 'self', 'minusWhy': 'обмен запишу позже', 'amt': [{'c': 'USD', 'a': -(have + 50)}]}
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'mn1', 'body': big}]}, tok['fm'])
        check('минус: запись принята, остаток −50 $', st == 200 and abs((r.get('bal') or {}).get('USD', 0) + 50) < 0.01)
        n = sqlite_db(d).execute("SELECT count(*) FROM audit WHERE action='minus'").fetchone()[0]
        check('минус: отмечен в журнале сервера', n == 1)
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'mn1', 'body': dict(big, st='cancelled')}]}, tok['fm'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        check('сотрудник получает остаток сейфа', isinstance(r.get('bal'), dict))
        # «Правила кассы»: «прочитал» ставит только сам человек
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'rulesAck': 1798400000000}}]}, tok['emp'])
        me = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'emp']
        check('правила: сотрудник отметил «прочитал»', me and me[-1].get('rulesAck') == 1798400000000)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'fm', 'body': {'id': 'fm', 'n': 'fm', 'rulesAck': 1798400000000}}]}, tok['emp'])
        check('правила: за другого отметить нельзя', {'kind': 'person', 'id': 'fm'} in r['rejected'])
        # Месячный лимит (28.12): ставит только CEO
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'ml': 750, 'mlFrom': 202701, 'mlStart': 0}}]}, tok['fm'])
        me = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'emp']
        check('месячный лимит: менеджер поставить не может', not me or not me[-1].get('ml'))
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'ml': 750, 'mlFrom': 202701, 'mlStart': 150}}]}, tok['boss'])
        me = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'emp']
        check('месячный лимит: CEO ставит', me and me[-1].get('ml') == 750 and me[-1].get('mlFrom') == 202701 and me[-1].get('mlStart') == 150)
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'n': 'emp', 'ml': None}}]}, tok['boss'])
        me = [x['body'] for x in r['docs'] if x['kind'] == 'person' and x['id'] == 'emp']
        check('месячный лимит: CEO убирает', me and not me[-1].get('ml'))
        # сброс учёта
        st, _ = call('/api/reset', {'word': 'СБРОС'}, tok['fm'])
        check('сброс: не администратору нельзя', st == 403)
        st, _ = call('/api/reset', {}, tok['adm'])
        check('сброс: без слова СБРОС нельзя', st == 400)
        sqlite_db(d).execute("UPDATE meta SET v='0' WHERE k='test_mode'").connection.commit()
        st, _ = call('/api/reset', {'word': 'сброс'}, tok['adm'])
        st2, r = call('/api/sync', {'since': 0, 'docs': []}, tok['adm'])
        kinds = {x['kind'] for x in r['docs']}
        check('сброс: операции удалены, люди остались', st == 200 and 'op' not in kinds and 'person' in kinds)
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'emp', 'body': {'id': 'emp', 'st': 'off'}}]}, tok['boss'])
        st, _ = call('/api/sync', {'since': 0, 'docs': []}, tok['emp'])
        check('отключённый теряет доступ сразу', st == 401)
    finally:
        srv.terminate()
        shutil.rmtree(d, ignore_errors=True)
    # Отчёт Excel: расход компании с чеком и возвратом остатка
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import importlib
    os.environ['KASSA_DATA'] = tempfile.mkdtemp()
    ka = importlib.import_module('kassa_api')
    ka.init()
    with ka.db() as c:
        t0 = 1766700000000
        docs = [
            {'id': 'o0', 'type': 'open', 't': t0 - 10, 'st': 'ok', 'who': 'fm', 'amt': [{'c': 'TMT', 'a': 5000}]},
            {'id': 'e1', 'type': 'take', 'pur': 'Расход компании', 't': t0, 'st': 'ok', 'who': 'emp', 'amt': [{'c': 'TMT', 'a': -1800}], 'items': [{'n': 'Печь', 'a': 900}, {'n': 'Меси', 'a': 700}]},
            {'id': 'r1', 'type': 'put', 'src': 'Возврат', 'retOf': 'e1', 't': t0 + 1000, 'st': 'ok', 'who': 'emp', 'amt': [{'c': 'TMT', 'a': 150}]},
            {'id': 'L1', 'type': 'loan', 't': t0 + 2000, 'st': 'self', 'who': 'fm', 'lender': 'Ахмет', 'agreed': 'CEO', 'amt': [{'c': 'USD', 'a': 2000}]},
            {'id': 'P1', 'type': 'lret', 'loanOf': 'L1', 't': t0 + 3000, 'st': 'self', 'who': 'fm', 'amt': [{'c': 'USD', 'a': -800}]},
            {'id': 'LC', 'type': 'take', 'pur': 'Расход компании', 't': t0 + 4500, 'st': 'ok', 'who': 'emp', 'lentBy': 'fm', 'amt': [{'c': 'TMT', 'a': -300}]},
            {'id': 'LP', 'type': 'lret', 'loanOf': 'LC', 't': t0 + 4600, 'st': 'self', 'who': 'fm', 'amt': [{'c': 'TMT', 'a': -300}]},
            {'id': 'LM', 'type': 'sal', 't': t0 + 4700, 'st': 'ok', 'who': 'emp', 'cl': True, 'lender': 'Айлар', 'note': 'аванс', 'amt': [{'c': 'TMT', 'a': -1000}]},
            {'id': 'P2', 'type': 'lret', 'loanOf': 'L1', 't': t0 + 4000, 'st': 'self', 'who': 'fm', 'amt': [{'c': 'TMT', 'a': -3600}], 'leq': {'c': 'USD', 'a': 200}},
        ]
        for x in docs:
            c.execute("INSERT INTO docs(kind,id,body,seq,by,at) VALUES('op',?,?,?,?,?)", (x['id'], json.dumps(x, ensure_ascii=False), 1, 'test', t0))
        names_all = [n for n, _ in ka.report_sheets(c, t0 - 5, t0 + 5000)]
        sh = dict(ka.report_sheets(c, t0 - 5, t0 + 5000))
    ops_rows = [r[2] for r in sh['Операции']]
    check('отчёт: расход — по чеку, вернул остаток, остаток не вернули', any('по чеку' in x for x in ops_rows) and any('вернул остаток' in x for x in ops_rows) and any('остаток не вернули' in x for x in ops_rows))
    check('отчёт: возврат помечен ссылкой на расход', any('возврат остатка к расходу от' in x for x in ops_rows))
    sv = {r[0]: r for r in sh['Сводка']}
    check('отчёт: «Сводка» — строки Было/Пришло/Ушло/Стало, колонки Манаты и Доллары', sh['Сводка'][0][1:3] == ['Манаты', 'Доллары'] and set(sv) >= {'Было', 'Пришло', 'Ушло', 'Стало'})
    check('отчёт: возврат остатка не считается приходом; «занял у коллеги» сейф не менял, возврат коллеге — расход', sv['Пришло'][1] == 0 and sv['Ушло'][1] == -1650 - 3600 - 300)
    check('отчёт: Было + Пришло + Ушло = Стало по каждой валюте', all(abs(sv['Было'][i] + sv['Пришло'][i] + sv['Ушло'][i] - sv['Стало'][i]) < 0.01 for i in (1, 2)))
    oh = sh['Операции'][0]
    check('отчёт: «Операции» — колонки «Манаты» и «Доллары» вместо «Сумма»/«Валюта»', oh[3:5] == ['Манаты', 'Доллары'] and 'Валюта' not in oh and 'Сумма' not in oh)
    otot = sh['Операции'][-1]
    check('отчёт: «Операции» — итог по каждой валюте', otot[0] == 'Итого' and isinstance(otot[3], (int, float)) and isinstance(otot[4], (int, float)))
    check('отчёт: займы у коллег не попали в «Операции» (отдельно от кассы)', not any('занял у' in x for x in ops_rows) and not any(r[0] and r[1] == 'emp' and r[3] == -1000 for r in sh['Операции'][1:-1]))
    cr = sh.get('Займы у коллег') or []
    check('отчёт: лист «Займы у коллег» — вернули из сейфа и вписанный руками «не вернули», итог «Должны коллегам»', len(cr) == 4 and cr[1][2] == 'fm' and cr[1][-2] == 'вернули из сейфа' and cr[2][2] == 'Айлар' and cr[2][3] == 'Зарплата' and cr[2][-2] == 'не вернули' and cr[3][0] == 'Должны коллегам' and cr[3][4] == 1000)
    check('отчёт: займ и возврат строками в «Операции»', any('Займ в кассу · у Ахмет' in x for x in ops_rows) and any('Возврат займа · Ахмет' in x for x in ops_rows))
    ln = sh.get('Займы') or []
    check('отчёт: лист «Займы» — займ, два возврата, осталось 1000 $', ln[1][1] == 'Ахмет' and ln[3][3] == 'возврат' and ln[3][-1] == '1 000 $')
    check('отчёт: лист «Займы» — только займы в кассу, без коллег', not any('коллег' in str(r[3]) for r in ln))
    check('«Из кассы»: «занял у коллеги» не попал, возврат коллеге попал', not any(r[3] == -300 and 'занял у' in r[2] for r in outs_all(sh)) and any(r[3] == -300 and 'Возврат займа' in r[2] for r in outs_all(sh)))
    import zipfile as _zf, io as _io
    long_sheets = [('Из кассы', [['Дата', 'Кто', 'Комментарий'], ['01.01', 'emp', 'Сумку на паджеро 300 манат. Ремонт глушителя 20 манат. Заднее зерколо 55.'], ['01.01', 'emp', 'Бензин']])]
    zw = _zf.ZipFile(_io.BytesIO(ka.xlsx_bytes(long_sheets, 'wrap')))
    xw = zw.read('xl/worksheets/sheet1.xml').decode()
    check('Excel «Текст в ячейке»: высота строки задана, колонка не шире 45', 'customHeight="1"' in xw and 'width="45"' in xw and len(zw.namelist()) and 'hyperlink' not in xw)
    zl = _zf.ZipFile(_io.BytesIO(ka.xlsx_bytes(long_sheets, 'link')))
    xl = zl.read('xl/worksheets/sheet1.xml').decode()
    wb = zl.read('xl/workbook.xml').decode()
    xc = zl.read('xl/worksheets/sheet2.xml').decode()
    check('Excel «Гиперссылка»: «полностью» → лист «Комментарии», оттуда «← назад»', 'Комментарии' in wb and 'полностью' in xl and "location=\"'Комментарии'!D2\"" in xl and '← назад' in xc and "location=\"'Из кассы'!C2\"" in xc)
    names = names_all
    check('отчёт: листы «В кассу» и «Из кассы» после «Операций»', names[:4] == ['Сводка', 'Операции', 'В кассу', 'Из кассы'])
    sh2 = sh
    ins = [r for r in sh2['В кассу'][1:] if r and r[0] != 'Итого']
    outs = [r for r in sh2['Из кассы'][1:] if r and r[0] != 'Итого']
    check('«В кассу»: займ, не возврат остатка', any('Займ' in r[2] for r in ins) and not any('возврат остатка' in r[2] for r in ins))
    check('«Из кассы»: расход, возврат займа и возврат остатка', any(r[3] == -1800 for r in outs) and any('Возврат займа' in r[2] for r in outs) and any('возврат остатка' in r[2] for r in outs))
    tot_in = [r for r in sh2['В кассу'] if r and r[0] == 'Итого']
    check('«В кассу»: одна строка «Итого», доллары в своей колонке', len(tot_in) == 1 and tot_in[0][4] == 2000)
    xb = ka.xlsx_bytes(list(sh.items()))
    import zipfile as _z, io as _io
    zz = _z.ZipFile(_io.BytesIO(xb))
    sty = zz.read('xl/styles.xml').decode()
    s1 = zz.read('xl/worksheets/sheet2.xml').decode()
    check('Excel: все ячейки по центру и с переносом', sty.count('horizontal="center" vertical="center" wrapText="1"') == 7 and ' s="' in s1 and '<c r="A1" t="inlineStr" s="1">' in s1)
    check('Excel: тысячи через разделитель', 'formatCode="#,##0"' in sty)
    shutil.rmtree(os.environ['KASSA_DATA'], ignore_errors=True)
    # Месячный лимит: 750 в месяц с января, взял 600 → 150; февраль +750 = 900; взял 1150 → долг 250; март → 500
    import datetime as _dt
    ms = lambda y, m, d=10: int(_dt.datetime(y, m, d, tzinfo=ka.TZ).timestamp() * 1000)
    pp = {'id': 'q', 'ml': 750, 'mlFrom': 202701, 'mlStart': 0}
    oo = [{'id': 'a', 'type': 'take', 'pur': 'Личное', 'who': 'q', 't': ms(2027, 1), 'st': 'ok', 'amt': [{'c': 'USD', 'a': -600}]},
          {'id': 'b', 'type': 'take', 'pur': 'Личное', 'who': 'q', 't': ms(2027, 2), 'st': 'ok', 'amt': [{'c': 'TMT', 'a': -18 * 1150}], 'rk': 18}]
    steps, _ = ka.ml_steps(oo, pp)
    check('лимит: январь 750 − 600 = 150', abs(steps['a'][1] - 150) < 0.01)
    check('лимит: февраль 150 + 750 = 900, взял 1150 (манатами по курсу 18) → долг 250', abs(steps['b'][0] - 900) < 0.01 and abs(steps['b'][1] + 250) < 0.01)
    ev = ka.push_event
    check('событие: новая заявка', ev(None, {'st': 'pend'}) == 'new' and ev({'st': 'draft'}, {'st': 'pend'}) == 'new')
    check('событие: ответ на вопрос', ev({'st': 'query'}, {'st': 'pend'}) == 'answer')
    check('событие: просьба исправить', ev({'st': 'ok'}, {'st': 'ok', 'fixReq': 'сумма'}) == 'fix')
    check('событие: правка своей заявки — без уведомления', ev({'st': 'pend'}, {'st': 'pend', 'note': 'x'}) is None)
    print('ИТОГ:', 'всё OK' if not fails else f'ошибок {fails}')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
