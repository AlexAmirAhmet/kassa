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
    for login, role in [('merdan', 'treasurer'), ('azamat', 'employee'), ('aziz', 'ceo'), ('serdar', 'admin')]:
        out = subprocess.run([sys.executable, API, 'adduser', login, login, role, login], env=env, capture_output=True, text=True, check=True).stdout
        codes[login] = out.split()[-1]
    srv = subprocess.Popen([sys.executable, API, 'serve'], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        time.sleep(1.5)
        tok = {k: call('/api/login', {'login': k, 'pin': v})[1].get('token') for k, v in codes.items()}
        check('все вошли', all(tok.values()))
        people = [{'kind': 'person', 'id': p, 'body': {'id': p, 'n': p, 'r': '', 'st': 'on'}} for p in codes]
        call('/api/sync', {'since': 0, 'docs': people}, tok['merdan'])

        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'a1', 'body': {'id': 'a1', 'who': 'azamat', 'st': 'ok', 'amt': []}}]}, tok['azamat'])
        a1 = [x for x in r['docs'] if x['id'] == 'a1']
        check('сотрудник: своя заявка принята как «ждёт»', a1 and a1[0]['body']['st'] == 'pend')
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'v1', 'body': {'id': 'v1', 'who': 'vepa', 'amt': []}}]}, tok['azamat'])
        check('сотрудник: чужую операцию записать нельзя', {'kind': 'op', 'id': 'v1'} in r['rejected'])

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'a1', 'body': {'id': 'a1', 'who': 'azamat', 'st': 'ok', 'amt': []}},
                                                 {'kind': 'op', 'id': 'm1', 'body': {'id': 'm1', 'who': 'merdan', 'st': 'self', 'amt': []}}]}, tok['merdan'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'a1', 'body': {'id': 'a1', 'who': 'azamat', 'st': 'pend', 'amt': [{'c': 'USD', 'a': -999}]}}]}, tok['azamat'])
        back = [x for x in r['docs'] if x['id'] == 'a1']
        check('сотрудник: подтверждённую менять нельзя, вернулась серверная', back and back[-1]['body']['st'] == 'ok' and back[-1]['body']['amt'] == [])
        check('сотрудник видит только свои операции', all(x['body'].get('who') == 'azamat' for x in r['docs'] if x['kind'] == 'op'))
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['aziz'])
        check('CEO видит все операции', len([x for x in r['docs'] if x['kind'] == 'op']) == 2)

        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'report', 'id': 'r1', 'body': {'id': 'r1', 'st': 'Отправлен'}}]}, tok['azamat'])
        check('сотрудник: отчёт CEO записать нельзя', {'kind': 'report', 'id': 'r1'} in r['rejected'])
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'report', 'id': 'r1', 'body': {'id': 'r1', 'st': 'Отправлен', 'c': 'x'}}]}, tok['merdan'])
        st, r = call('/api/sync', {'since': 0, 'docs': [{'kind': 'report', 'id': 'r1', 'body': {'id': 'r1', 'st': 'Азиз прочитал', 'c': 'подменил', 'rt': 5}}]}, tok['aziz'])
        rep = [x for x in r['docs'] if x['id'] == 'r1'][-1]['body']
        check('CEO отмечает прочитанным, но текст не меняет', rep['st'] == 'Азиз прочитал' and rep['c'] == 'x')

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new1', 'body': {'id': 'new1', 'n': 'Новый', 'st': 'on', 'rights': 'admin'}}]}, tok['merdan'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['serdar'])
        nw = [x for x in r['docs'] if x['id'] == 'new1'][-1]['body']
        check('казначей добавляет человека только как «ждёт», без прав', nw['st'] == 'wait' and nw['rights'] == 'employee')
        st, r = call('/api/adduser', {'person': 'new1', 'login': 'New1'}, tok['serdar'])
        check('администратор выдаёт вход', st == 200 and len(r.get('code', '')) == 6)
        st2, r2 = call('/api/login', {'login': 'new1', 'pin': r['code']})
        check('до утверждения Азизом вход закрыт', st2 == 403 and 'утверждён' in r2.get('error', ''))
        st3, _ = call('/api/adduser', {'person': 'new1', 'login': 'x'}, tok['merdan'])
        check('казначей вход выдать не может', st3 == 403)
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'new1', 'body': {'id': 'new1', 'st': 'on', 'lim': {'USD': 100}}}]}, tok['aziz'])
        st4, r4 = call('/api/login', {'login': 'new1', 'pin': r['code']})
        check('после утверждения вход открыт', st4 == 200)

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'azamat', 'body': {'id': 'azamat', 'n': 'azamat', 'r': 'Куратор', 'st': 'on', 'rights': 'treasurer'}}]}, tok['serdar'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['azamat'])
        check('права от администратора сразу меняют роль', r['user']['role'] == 'treasurer')
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'azamat', 'body': {'id': 'azamat', 'n': 'azamat', 'st': 'on', 'rights': 'employee'}}]}, tok['serdar'])

        img = base64.b64encode(b'\xff\xd8 test jpeg').decode()
        st, _ = call('/api/photo/put', {'id': 'a1', 'data': img}, tok['azamat'])
        check('сотрудник загружает фото к своей операции', st == 200)
        st, r = call('/api/photo/get', {'id': 'a1'}, tok['merdan'])
        check('казначей видит фото', st == 200 and r['data'] == img)
        st, _ = call('/api/photo/get', {'id': 'm1'}, tok['azamat'])
        check('сотрудник не видит чужое фото', st == 403)
        st, _ = call('/api/photo/get', {'id': '../etc'}, tok['merdan'])
        check('путь к фото не выходит из папки', st == 400)

        call('/api/sync', {'since': 0, 'docs': [{'kind': 'ticket', 'id': 't1', 'body': {'id': 't1', 'who': 'azamat', 'st': 'Решено', 'text': 'вопрос'}}]}, tok['azamat'])
        st, r = call('/api/sync', {'since': 0, 'docs': []}, tok['serdar'])
        t1 = [x for x in r['docs'] if x['id'] == 't1'][-1]['body']
        check('обращение приходит администратору со статусом «Отправлено»', t1['st'] == 'Отправлено')
        def call_as(path, body, as_):
            data = json.dumps(body).encode()
            req = urllib.request.Request(f'https://localhost:{PORT}{path}', data=data, method='POST')
            req.add_header('Authorization', 'Bearer ' + tok['serdar'])
            req.add_header('X-As', as_)
            with urllib.request.urlopen(req, context=ctx, timeout=10) as r:
                return json.loads(r.read())
        r = call_as('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'x9', 'body': {'id': 'x9', 'who': 'azamat', 'amt': []}}]}, 'azamat')
        check('режим проверки: администратор как Азамат', r['user']['role'] == 'employee' and r['user']['person'] == 'azamat' and r['accepted'] == 1)
        check('режим проверки: видно только то, что видит Азамат', all(x['body'].get('who') == 'azamat' for x in r['docs'] if x['kind'] == 'op'))
        r = call_as('/api/sync', {'since': 0, 'docs': [{'kind': 'op', 'id': 'x9', 'body': {'id': 'x9', 'who': 'azamat', 'st': 'ok', 'amt': []}}]}, 'merdan')
        check('режим проверки: администратор как Мердан подтверждает', [x for x in r['docs'] if x['id'] == 'x9'][-1]['body']['st'] == 'ok')
        req = urllib.request.Request(f'https://localhost:{PORT}/api/sync', data=b'{}', method='POST')
        req.add_header('Authorization', 'Bearer ' + tok['vepa'] if 'vepa' in tok else 'Bearer ' + tok['merdan'])
        req.add_header('X-As', 'aziz')
        with urllib.request.urlopen(req, context=ctx, timeout=10) as rr:
            check('не администратору режим проверки недоступен', json.loads(rr.read())['user']['role'] == 'treasurer')
        call('/api/sync', {'since': 0, 'docs': [{'kind': 'person', 'id': 'azamat', 'body': {'id': 'azamat', 'st': 'off'}}]}, tok['aziz'])
        st, _ = call('/api/sync', {'since': 0, 'docs': []}, tok['azamat'])
        check('отключённый теряет доступ сразу', st == 401)
    finally:
        srv.terminate()
        shutil.rmtree(d, ignore_errors=True)
    print('ИТОГ:', 'всё OK' if not fails else f'ошибок {fails}')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
