#!/usr/bin/env python3
"""Коннектор Vault для Claude (MCP по https). Только чтение. Только стандартная библиотека.

Адрес: https://ХОСТ:8446/mcp/<секрет>. Без секрета в адресе сервер ничего не отдаёт.
Выключатель — файл kassa-data/mcp-state/off (ставит администратор в приложении).
Запуск: python3 vault_mcp.py serve   (служба vault-mcp)
"""
import json
import os
import re
import sqlite3
import ssl
import subprocess
import sys
import threading
import time
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DATA = os.environ.get('KASSA_DATA', '/home/deploy/kassa-data')
DB = os.path.join(DATA, 'kassa.db')
STATE = os.path.join(DATA, 'mcp-state')
TOKEN_FILE = os.path.join(DATA, 'mcp-token')
PORT = int(os.environ.get('MCP_PORT', '8446'))
CERT = os.environ.get('MCP_CERT', '')
KEY = os.environ.get('MCP_KEY', '')
TZ = timezone(timedelta(hours=5))
VERSION = '2025-06-18'

NAMES = {'take': 'Из кассы', 'put': 'В кассу', 'exch': 'Обмен', 'xfer': 'Из другой кассы', 'ret': 'Возврат долга',
         'rep': 'Отчёт по чеку', 'sal': 'Зарплата', 'open': 'Начальный остаток', 'ceo': 'CEO', 'loan': 'Займ в кассу',
         'lret': 'Возврат займа', 'recount': 'Пересчёт'}
STATUS = {'ok': 'подтверждено', 'self': 'подтверждено', 'pend': 'ждёт подтверждения', 'query': 'на уточнении',
          'draft': 'не оформлено', 'cancelled': 'отменено', 'fixwait': 'исправление ждёт CEO'}


def token():
    try:
        with open(TOKEN_FILE) as f:
            return f.read().strip()
    except OSError:
        return ''


def is_on():
    return not os.path.exists(os.path.join(STATE, 'off'))


def touch():
    try:
        os.makedirs(STATE, exist_ok=True)
        with open(os.path.join(STATE, 'last'), 'w') as f:
            f.write(str(int(time.time() * 1000)))
    except OSError:
        pass


def db():
    c = sqlite3.connect(f'file:{DB}?mode=ro', uri=True, timeout=10)
    c.execute('PRAGMA query_only=1')
    return c


def docs(c, kind):
    return [json.loads(r[0]) for r in c.execute('SELECT body FROM docs WHERE kind=?', (kind,))]


def mask(s):
    s = re.sub(r'\b\d{1,3}(\.\d{1,3}){3}\b', 'x.x.x.x', str(s))
    s = re.sub(r'(?i)(bearer|token|key|secret|pin)([=: ]+)[A-Za-z0-9._\-]{8,}', r'\1\2***', s)
    return s


def when(ms):
    try:
        return datetime.fromtimestamp(int(ms) / 1000, TZ).strftime('%d.%m.%Y %H:%M')
    except (TypeError, ValueError, OSError):
        return ''


def names(c):
    return {p.get('id'): p.get('n', p.get('id')) for p in docs(c, 'person')}


def amt_txt(op):
    sym = {'USD': '$', 'TMT': 'ман', 'RUB': '₽', 'EUR': '€'}
    return ', '.join(f"{float(a.get('a') or 0):+,.2f}".replace(',', ' ') + ' ' + sym.get(a.get('c'), a.get('c') or '') for a in op.get('amt') or [])


def active(op):
    return op.get('st') not in ('cancelled', 'fixwait')


# ---------------- инструменты ----------------

def t_summary(c, a):
    ops = docs(c, 'op')
    bal = {}
    for o in ops:
        if not active(o) or o.get('legacy') or o.get('lentBy'):
            continue  # старый долг и «занял у коллеги» сейф не меняют
        for x in o.get('amt') or []:
            bal[x.get('c')] = round(bal.get(x.get('c'), 0) + float(x.get('a') or 0), 2)
    cfg = (docs(c, 'cfg') or [{}])[0]
    nm = names(c)
    hand = next((h for h in docs(c, 'hand') if h.get('active')), None)
    return {
        'сейчас': datetime.now(TZ).strftime('%d.%m.%Y %H:%M'),
        'остаток_в_сейфе': {k: v for k, v in bal.items() if abs(v) > 0.004},
        'ждут_подтверждения': sum(1 for o in ops if o.get('st') == 'pend'),
        'на_уточнении': sum(1 for o in ops if o.get('st') == 'query'),
        'не_оформлено': sum(1 for o in ops if o.get('st') == 'draft'),
        'просят_исправить': sum(1 for o in ops if o.get('fixReq') and not o.get('fixedBy')),
        'исправления_ждут_CEO': sum(1 for o in ops if o.get('st') == 'fixwait'),
        'займы_открытые': sum(1 for o in ops if (o.get('type') == 'loan' or o.get('lentBy')) and active(o) and not o.get('rev')),
        'заняли_у_коллег_ждут_подтверждения': sum(1 for o in ops if o.get('lentBy') and not o.get('lentAck') and active(o) and not o.get('rev')),
        'учётный_курс': cfg.get('acct'),
        'ручные_курсы': cfg.get('rates'),
        'замена_менеджера': None if not hand else {'передал': nm.get(hand.get('from')), 'замещает': nm.get(hand.get('to')), 'до': hand.get('until') or 'до отмены', 'с': when(hand.get('t0'))},
        'всего_записей': len(ops),
    }


def t_journal(c, a):
    days = max(1, min(int(a.get('days') or 7), 3650))
    limit = max(1, min(int(a.get('limit') or 100), 1000))
    who = str(a.get('person') or '').strip().lower()
    st = str(a.get('status') or '').strip()
    since = (time.time() - days * 86400) * 1000
    nm = names(c)
    out = []
    for o in sorted(docs(c, 'op'), key=lambda o: o.get('t', 0), reverse=True):
        if o.get('t', 0) < since:
            continue
        n = nm.get(o.get('who'), o.get('who'))
        if who and who not in str(n).lower() and who != str(o.get('who')).lower():
            continue
        if st and o.get('st') != st:
            continue
        out.append({'id': o.get('id'), 'когда': when(o.get('t')), 'кто': n, 'записал': nm.get(o.get('by'), o.get('by')),
                    'вид': NAMES.get(o.get('type'), o.get('type')), 'цель': o.get('pur'), 'откуда': o.get('src'),
                    'занял_у_коллеги': ({'у_кого': nm.get(o['lentBy'], o['lentBy']), 'коллега_подтвердил': bool(o.get('lentAck')), 'сейф_не_менялся': True} if o.get('lentBy') else None),
                    'больше_остатка_причина': o.get('minusWhy'),
                    'сумма': amt_txt(o), 'статус': STATUS.get(o.get('st'), o.get('st')), 'комментарий': o.get('note') or None,
                    'вопрос': o.get('q'), 'просьба_исправить': o.get('fixReq'), 'замещал': nm.get(o.get('dep')) if o.get('dep') else None,
                    'контекст': o.get('items') or None, 'журнал': o.get('log')[-5:] if o.get('log') else None})
        if len(out) >= limit:
            break
    return {'период_дней': days, 'найдено': len(out), 'записи': out}


def t_people(c, a):
    seen = {r[0]: r[1] for r in c.execute('SELECT login, MAX(last) FROM tokens GROUP BY login')}
    users = {r[1]: {'вход': r[0], 'роль_входа': r[2], 'активен': bool(r[3]), 'был': when(seen.get(r[0])) if seen.get(r[0]) else 'не входил'}
             for r in c.execute('SELECT login, person, role, active FROM users')}
    out = []
    for p in docs(c, 'person'):
        out.append({'id': p.get('id'), 'имя': p.get('n'), 'должность': p.get('r'), 'статус': p.get('st'), 'права': p.get('rights'),
                    'лимит': p.get('lim'), 'оклад': p.get('sal'), **users.get(p.get('id'), {'вход': None})})
    pushes = [r[0] for r in c.execute('SELECT login FROM push')] if _has(c, 'push') else []
    return {'люди': out, 'уведомления_включены_у': pushes}


def t_tickets(c, a):
    nm = names(c)
    ts = sorted(docs(c, 'ticket'), key=lambda t: t.get('t', 0), reverse=True)[: max(1, min(int(a.get('limit') or 50), 500))]
    return [{'когда': when(t.get('t')), 'кто': nm.get(t.get('who'), t.get('who')), 'тема': t.get('topic'), 'текст': t.get('text'),
             'статус': t.get('st'), 'ответ': t.get('reply')} for t in ts]


def _has(c, table):
    return c.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", (table,)).fetchone() is not None


def t_errors(c, a):
    n = max(1, min(int(a.get('limit') or 20), 200))
    crashes = []
    if _has(c, 'crashes'):
        crashes = [{'когда': when(r[0]), 'кто': r[1], 'сборка': r[2], 'текст': mask(r[3])}
                   for r in c.execute('SELECT at, login, build, text FROM crashes ORDER BY at DESC LIMIT ?', (n,))]
    try:
        log = subprocess.run(['journalctl', '-u', 'kassa-api', '-n', str(n * 5), '--no-pager', '-o', 'short-iso'],
                             capture_output=True, text=True, timeout=15).stdout.splitlines()
    except Exception as e:
        log = [f'журнал недоступен: {e!r}']
    return {'падения_приложения': crashes, 'журнал_сервера': [mask(x) for x in log][-n * 5:]}


def t_activity(c, a):
    n = max(1, min(int(a.get('limit') or 100), 1000))
    kinds = str(a.get('action') or '').strip()
    q = 'SELECT at, login, action, detail FROM audit' + (' WHERE action=?' if kinds else '') + ' ORDER BY at DESC LIMIT ?'
    rows = c.execute(q, ((kinds, n) if kinds else (n,))).fetchall()
    return [{'когда': when(r[0]), 'вход': r[1], 'действие': r[2], 'подробно': mask(r[3])} for r in rows]


def t_doc(c, a):
    kind = str(a.get('kind') or 'op')
    did = str(a.get('id') or '')
    if kind not in ('op', 'person', 'ticket', 'report', 'cfg', 'xls', 'recount', 'hand', 'arch'):
        return {'ошибка': 'неизвестный вид'}
    r = c.execute('SELECT body, seq, by, at FROM docs WHERE kind=? AND id=?', (kind, did)).fetchone()
    if not r:
        return {'ошибка': 'не найдено'}
    return {'документ': json.loads(r[0]), 'seq': r[1], 'кем': mask(r[2]), 'когда': when(r[3])}


TOOLS = [
    ('vault_summary', 'Сводка сейфа Vault: остаток по валютам, сколько ждут подтверждения, на уточнении, исправления, займы, курсы, замена менеджера.', {}, t_summary),
    ('vault_journal', 'Журнал записей кассы за период: кто, что, сумма, статус, комментарии, контекст. Фильтры: дни, человек, статус (ok, pend, query, draft, cancelled, fixwait).',
     {'days': {'type': 'integer', 'description': 'за сколько последних дней (по умолчанию 7)'}, 'person': {'type': 'string', 'description': 'имя или id человека'},
      'status': {'type': 'string'}, 'limit': {'type': 'integer', 'description': 'сколько записей максимум (по умолчанию 100)'}}, t_journal),
    ('vault_people', 'Люди Vault: имя, должность, права, статус, лимит, оклад, логин, когда был на связи, у кого включены уведомления.', {}, t_people),
    ('vault_tickets', 'Обращения к администратору: тема, текст, статус, ответ.', {'limit': {'type': 'integer'}}, t_tickets),
    ('vault_errors', 'Ошибки: падения приложения у людей (присланные телефонами) и журнал сервера учёта. IP и секреты скрыты.', {'limit': {'type': 'integer'}}, t_errors),
    ('vault_activity', 'Журнал действий сервера: входы, неудачные входы, синхронизация (принято/отклонено), приглашения, сброс. Фильтр action: login, login_fail, sync, invite, reset, backup_get.',
     {'limit': {'type': 'integer'}, 'action': {'type': 'string'}}, t_activity),
    ('vault_document', 'Один документ целиком по виду и номеру (op, person, ticket, report, cfg, xls, recount, hand, arch).',
     {'kind': {'type': 'string'}, 'id': {'type': 'string'}}, t_doc),
]


def tools_list():
    return [{'name': n, 'description': d, 'inputSchema': {'type': 'object', 'properties': p},
             'annotations': {'readOnlyHint': True, 'destructiveHint': False, 'openWorldHint': False}} for n, d, p, _ in TOOLS]


def handle(msg):
    mid, method, params = msg.get('id'), msg.get('method'), msg.get('params') or {}
    if mid is None:
        return None  # уведомление: ответа не нужно
    def ok(res):
        return {'jsonrpc': '2.0', 'id': mid, 'result': res}
    if method == 'initialize':
        return ok({'protocolVersion': params.get('protocolVersion') or VERSION, 'capabilities': {'tools': {'listChanged': False}},
                   'serverInfo': {'name': 'vault', 'version': '1.0'},
                   'instructions': 'Vault — учёт наличных главного сейфа (Ашхабад). Только чтение. Суммы: USD, TMT (манат), RUB, EUR. Время — Ашхабад (UTC+5).'})
    if method == 'ping':
        return ok({})
    if method == 'tools/list':
        return ok({'tools': tools_list()})
    if method == 'tools/call':
        name = params.get('name')
        fn = next((f for n, _, _, f in TOOLS if n == name), None)
        if not fn:
            return {'jsonrpc': '2.0', 'id': mid, 'error': {'code': -32602, 'message': 'Нет такого инструмента'}}
        try:
            with db() as c:
                res = fn(c, params.get('arguments') or {})
            return ok({'content': [{'type': 'text', 'text': json.dumps(res, ensure_ascii=False, indent=1, default=str)}], 'isError': False})
        except Exception as e:
            return ok({'content': [{'type': 'text', 'text': f'Ошибка: {e!r}'}], 'isError': True})
    if method in ('resources/list', 'prompts/list'):
        return ok({method.split('/')[0]: []})
    return {'jsonrpc': '2.0', 'id': mid, 'error': {'code': -32601, 'message': 'Метод не поддерживается'}}


class H(BaseHTTPRequestHandler):
    server_version = 'vault-mcp'
    sys_version = ''

    def log_message(self, fmt, *args):
        pass

    def _allowed(self):
        t = token()
        return bool(t) and len(t) >= 24 and self.path.split('?')[0] == f'/mcp/{t}'

    def _send(self, code, obj=None):
        body = b'' if obj is None else json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        if obj is not None:
            self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == '/health':
            return self._send(200, {'ok': True})
        self._send(405 if self._allowed() else 404, None)

    def do_DELETE(self):
        self._send(405 if self._allowed() else 404, None)

    def do_POST(self):
        if not self._allowed():
            return self._send(404, None)
        if not is_on():
            return self._send(403, {'jsonrpc': '2.0', 'id': None, 'error': {'code': -32000, 'message': 'Коннектор выключен в Vault'}})
        try:
            n = int(self.headers.get('Content-Length') or 0)
            if n > 1_000_000:
                return self._send(413, None)
            msg = json.loads(self.rfile.read(n) or b'{}')
        except (ValueError, json.JSONDecodeError):
            return self._send(400, {'jsonrpc': '2.0', 'id': None, 'error': {'code': -32700, 'message': 'Неверный JSON'}})
        touch()
        if isinstance(msg, list):
            out = [r for r in (handle(m) for m in msg if isinstance(m, dict)) if r is not None]
            return self._send(200, out) if out else self._send(202, None)
        r = handle(msg) if isinstance(msg, dict) else None
        return self._send(200, r) if r is not None else self._send(202, None)


class TLSServer(ThreadingHTTPServer):
    daemon_threads = True

    def finish_request(self, request, client_address):
        request.settimeout(30)
        try:
            tls = self.ctx.wrap_socket(request, server_side=True)
        except (ssl.SSLError, OSError):
            return
        super().finish_request(tls, client_address)

    def handle_error(self, request, client_address):
        pass


def _reload_cert(srv):
    """Сертификат обновляется (Let's Encrypt) — подхватываем без перезапуска."""
    m = os.path.getmtime(CERT)
    while True:
        time.sleep(3600)
        try:
            if os.path.getmtime(CERT) != m:
                m = os.path.getmtime(CERT)
                ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
                ctx.minimum_version = ssl.TLSVersion.TLSv1_2
                ctx.load_cert_chain(CERT, KEY)
                srv.ctx = ctx
        except OSError:
            pass


def _watch_self():
    """Файл обновили (выкладка из CI) — выходим, systemd перезапустит."""
    path = os.path.abspath(__file__)
    m = os.path.getmtime(path)
    while True:
        time.sleep(10)
        try:
            if os.path.getmtime(path) != m:
                os._exit(0)
        except OSError:
            pass


def serve():
    if not CERT or not KEY:
        sys.exit('нужны MCP_CERT и MCP_KEY')
    srv = TLSServer(('0.0.0.0', PORT), H)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_2
    ctx.load_cert_chain(CERT, KEY)
    srv.ctx = ctx
    threading.Thread(target=_reload_cert, args=(srv,), daemon=True).start()
    threading.Thread(target=_watch_self, daemon=True).start()
    print(f'vault mcp on :{PORT}', flush=True)
    srv.serve_forever()


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == 'serve':
        serve()
    elif len(sys.argv) > 1 and sys.argv[1] == 'selftest':
        with db() as c:
            for n, _, _, f in TOOLS:
                f(c, {})
                print('OK', n)
    else:
        print(__doc__)
