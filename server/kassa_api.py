#!/usr/bin/env python3
"""Сервер учёта Vault. Только стандартная библиотека Python 3.

Хранит документы (операции, люди, пересчёты) в SQLite. Каждое изменение
получает номер seq; телефон забирает всё, что новее его последнего номера.

Запуск сервиса:   python3 kassa_api.py serve
Новый вход:       python3 kassa_api.py adduser ЛОГИН "Имя" РОЛЬ ID_ЧЕЛОВЕКА
Список входов:    python3 kassa_api.py users
Резервная копия:  python3 kassa_api.py backup
Сброс учёта:      python3 kassa_api.py reset
Тестовый период:  python3 kassa_api.py testmode on|off
Проверка push:    python3 kassa_api.py pushtest [ЛОГИН]
"""
import base64
import subprocess
import urllib.error
import urllib.request
import urllib.parse
import hashlib
import re
import hmac
import json
import os
import secrets
import sqlite3
import ssl
import sys
import threading
import time
import zipfile
from datetime import datetime, timedelta, timezone
from xml.sax.saxutils import escape as xesc
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOME = os.path.expanduser('~')
DATA = os.environ.get('KASSA_DATA', os.path.join(HOME, 'kassa-data'))
DB = os.path.join(DATA, 'kassa.db')
CERT = os.path.join(DATA, 'tls', 'cert.pem')
KEY = os.path.join(DATA, 'tls', 'key.pem')
PORT = int(os.environ.get('KASSA_PORT', '8443'))
KINDS = ('op', 'person', 'recount', 'ticket', 'report', 'cfg', 'xls', 'arch', 'pcn', 'hand')
ROLES = ('treasurer', 'ceo', 'admin', 'employee')
MAX_BODY = 28_000_000  # архив старых файлов до ~20 МБ
MAX_ARCH = 20_000_000
TZ = timezone(timedelta(hours=float(os.environ.get('KASSA_TZ', '5'))))  # время компании (Ашхабад)
MAX_PHOTO = 600_000  # телефон сжимает чек до ~100–150 КБ; больше — просим дожать (413)

_lock = threading.Lock()
_fails = {}  # ip -> [count, first_time]


def db():
    c = sqlite3.connect(DB, timeout=30)
    c.execute('PRAGMA journal_mode=WAL')
    c.execute('PRAGMA busy_timeout=30000')
    return c


def init():
    os.makedirs(DATA, exist_ok=True)
    with db() as c:
        c.executescript('''
        CREATE TABLE IF NOT EXISTS docs(
          kind TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL,
          seq INTEGER NOT NULL, by TEXT NOT NULL, at INTEGER NOT NULL,
          PRIMARY KEY(kind, id));
        CREATE INDEX IF NOT EXISTS docs_seq ON docs(seq);
        CREATE TABLE IF NOT EXISTS users(
          login TEXT PRIMARY KEY, name TEXT NOT NULL, role TEXT NOT NULL,
          person TEXT NOT NULL, salt TEXT NOT NULL, hash TEXT NOT NULL,
          active INTEGER NOT NULL DEFAULT 1, created INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS tokens(
          hash TEXT PRIMARY KEY, login TEXT NOT NULL, created INTEGER NOT NULL, last INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS invites(
          token TEXT PRIMARY KEY, login TEXT NOT NULL, person TEXT NOT NULL, exp INTEGER NOT NULL, used INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE IF NOT EXISTS push(
          token TEXT PRIMARY KEY, login TEXT NOT NULL, person TEXT NOT NULL, lang TEXT NOT NULL, at INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS crashes(
          at INTEGER NOT NULL, login TEXT NOT NULL, build TEXT NOT NULL, text TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS audit(
          at INTEGER NOT NULL, login TEXT NOT NULL, action TEXT NOT NULL, detail TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS trainer(
          at INTEGER NOT NULL, person TEXT NOT NULL, role TEXT NOT NULL, task TEXT NOT NULL, ok INTEGER NOT NULL);
        ''')
        c.execute("INSERT OR IGNORE INTO meta VALUES('seq','0')")
        c.execute("INSERT OR IGNORE INTO meta VALUES('epoch',?)", (secrets.token_hex(8),))
        c.execute("INSERT OR IGNORE INTO meta VALUES('test_mode','1')")
        migrate(c)


def migrate(c):
    """Права людей берутся из документа человека; если их там нет — из роли входа."""
    for person, role in c.execute('SELECT person, role FROM users').fetchall():
        p = get_doc(c, 'person', person)
        if p is not None and p.get('rights') not in ROLES and role in ROLES:
            p['rights'] = role
            put_doc(c, {'login': 'server'}, 'person', person, p)


def pin_hash(pin, salt):
    return hashlib.pbkdf2_hmac('sha256', pin.encode(), bytes.fromhex(salt), 200_000).hex()


def tok_hash(tok):
    return hashlib.sha256(tok.encode()).hexdigest()


def now_ms():
    return int(time.time() * 1000)


def next_seq(c):
    s = int(c.execute("SELECT v FROM meta WHERE k='seq'").fetchone()[0]) + 1
    c.execute("UPDATE meta SET v=? WHERE k='seq'", (str(s),))
    return s


def audit(c, login, action, detail=''):
    c.execute('INSERT INTO audit VALUES(?,?,?,?)', (now_ms(), login, action, detail[:500]))


# ---------------- API ----------------

class ApiError(Exception):
    def __init__(self, code, msg):
        super().__init__(msg)
        self.code = code
        self.msg = msg


def user_by_token(c, auth, as_=None):
    if not auth or not auth.startswith('Bearer '):
        raise ApiError(401, 'Нужен вход')
    h = tok_hash(auth[7:].strip())
    row = c.execute('SELECT u.login,u.name,u.role,u.person,u.active FROM tokens t JOIN users u ON u.login=t.login WHERE t.hash=?', (h,)).fetchone()
    if not row or not row[4]:
        raise ApiError(401, 'Вход устарел, войдите снова')
    if (get_doc(c, 'person', row[3]) or {}).get('st') in ('off', 'rejected'):
        raise ApiError(401, 'Вход отключён')
    c.execute('UPDATE tokens SET last=? WHERE hash=?', (now_ms(), h))
    pd = get_doc(c, 'person', row[3]) or {}
    u = {'login': row[0], 'name': pd.get('n') or row[1], 'role': row[2], 'person': row[3]}
    if as_ and u['role'] == 'admin' and as_ != u['person']:
        # Режим проверки: администратор смотрит глазами другого человека. Только просмотр — записи отклоняются.
        p = get_doc(c, 'person', as_)
        if not p:
            raise ApiError(400, 'Нет такого человека')
        r = c.execute('SELECT role FROM users WHERE person=?', (as_,)).fetchone()
        role = r[0] if r else (p.get('rights') if p.get('rights') in ROLES else 'employee')
        u = {'login': f"{row[0]}>{as_}", 'name': p.get('n', as_), 'role': role, 'person': as_, 'real': 'admin'}
    return with_hand(c, u)


def hand_state(c):
    """Действующая передача должности менеджера или None (по последний день включительно)."""
    h = get_doc(c, 'hand', 'main')
    if not h or not h.get('active'):
        return None
    until = h.get('until')
    if until:
        try:
            end = datetime.strptime(until, '%Y-%m-%d').replace(tzinfo=TZ) + timedelta(days=1)
        except ValueError:
            return None
        if datetime.now(TZ) >= end:
            return None
    return h


def with_hand(c, u):
    """Менеджер всегда один: на время замены права у замещающего, у передавшего — пауза."""
    h = hand_state(c)
    if not h:
        return u
    if u['person'] == h.get('from') and u['role'] == 'treasurer':
        u = {**u, 'role': 'employee', 'paused': True}
    elif u['person'] == h.get('to') and u['role'] != 'admin':
        u = {**u, 'role': 'treasurer', 'dep': h.get('from')}
    return u


def managers(c):
    """Кто сейчас менеджер (с учётом замены)."""
    h = hand_state(c)
    ps = {r[0] for r in c.execute("SELECT person FROM users WHERE role='treasurer' AND active=1")}
    if h:
        ps.discard(h.get('from'))
        ps.add(h.get('to'))
    return ps


def clean_hand(c, u, b, old):
    me = u['person']
    live = hand_state(c)
    if b.get('active'):
        if u['role'] != 'treasurer' or u.get('dep') or u.get('real') or live:
            return None
        to = str(b.get('to') or '')
        p = get_doc(c, 'person', to)
        urow = c.execute('SELECT role, active FROM users WHERE person=?', (to,)).fetchone()
        if not p or to == me or p.get('st', 'on') != 'on' or not urow or not urow[1] or urow[0] == 'admin':
            return None
        until = b.get('until') or None
        if until is not None:
            try:
                d = datetime.strptime(str(until), '%Y-%m-%d').date()
            except ValueError:
                return None
            if d < datetime.now(TZ).date():
                return None
            until = d.isoformat()
        me_n = (get_doc(c, 'person', me) or {}).get('n') or u.get('name') or me
        return {'id': 'main', 'active': True, 'from': me, 'fromN': me_n, 'to': to, 'toN': p.get('n', to),
                't0': now_ms(), 'until': until, 'note': str(b.get('note') or '').strip()[:200]}
    # Вернуть должность: передавший или администратор.
    if not old or not old.get('active'):
        return None
    if not ((u.get('paused') and old.get('from') == me) or (u['role'] == 'admin' and not u.get('real')) or (not live and old.get('from') == me)):
        return None
    return {**old, 'active': False, 't1': now_ms(), 'endBy': me}


def api_login(c, body, ip):
    f = _fails.get(ip)
    if f and f[0] >= 8 and time.time() - f[1] < 900:
        raise ApiError(429, 'Слишком много попыток. Подождите 15 минут')
    login = str(body.get('login', '')).strip().lower()
    pin = str(body.get('pin', ''))
    row = c.execute('SELECT salt,hash,active,name,role,person FROM users WHERE login=?', (login,)).fetchone()
    if not row or not row[2] or not hmac.compare_digest(pin_hash(pin, row[0]), row[1]):
        if not f or time.time() - f[1] >= 900:
            _fails[ip] = [1, time.time()]
        else:
            f[0] += 1
        known = 'есть' if row else 'нет такого'
        audit(c, login or '?', 'login_fail', f'{ip} логин:{known} символов:{len(pin)} цифры:{pin.isdigit()}')
        c.commit()  # запись о неудаче сохраняем, хотя запрос отклонён
        raise ApiError(403, 'Неверный логин или код')
    _fails.pop(ip, None)
    st = (get_doc(c, 'person', row[5]) or {}).get('st', 'on')
    if st == 'wait':
        raise ApiError(403, 'Вход ещё не утверждён CEO')
    if st in ('off', 'rejected'):
        raise ApiError(403, 'Вход отключён')
    tok = secrets.token_urlsafe(32)
    c.execute('INSERT INTO tokens VALUES(?,?,?,?)', (tok_hash(tok), login, now_ms(), now_ms()))
    audit(c, login, 'login', ip)
    pn = (get_doc(c, 'person', row[5]) or {}).get('n') or row[3]
    return {'token': tok, 'user': {'login': login, 'name': pn, 'role': row[4], 'person': row[5]}}


def get_doc(c, kind, did):
    r = c.execute('SELECT body FROM docs WHERE kind=? AND id=?', (kind, did)).fetchone()
    return json.loads(r[0]) if r else None


DONE = ('ok', 'self', 'cancelled')


FIX_KEYS = ('rev', 'fixOf', 'fixedBy', 'fixWhy', 'want')


def ops_ref(c, oid):
    """Записи исправления к операции oid: сторно и новая."""
    out = []
    for (body,) in c.execute("SELECT body FROM docs WHERE kind='op' AND body LIKE ?", ('%' + oid + '%',)).fetchall():
        b = json.loads(body)
        if b.get('rev') == oid or b.get('fixOf') == oid:
            out.append(b)
    return out


def in_report(c, t):
    """Время t уже попало в отчёт CEO или в утверждённый автоотчёт Excel."""
    for (body,) in c.execute("SELECT body FROM docs WHERE kind='report'").fetchall():
        x = json.loads(body)
        if int(x.get('s') or 0) <= t <= int(x.get('e') or 0):
            return True
    for (body,) in c.execute("SELECT body FROM docs WHERE kind='xls'").fetchall():
        x = json.loads(body)
        if x.get('st') == 'ok' and x.get('kind') != 'r' and int(x.get('s') or 0) <= t <= int(x.get('e') or 0):
            return True
    return False


def regen_xls(c, times):
    """После «да» CEO: утверждённые отчёты за эти даты собираются заново — версия N, старая остаётся."""
    for (body,) in c.execute("SELECT body FROM docs WHERE kind='xls'").fetchall():
        x = json.loads(body)
        if x.get('st') != 'ok' or x.get('old'):
            continue
        if not any(int(x.get('s') or 0) <= t <= int(x.get('e') or 0) for t in times):
            continue
        v = int(x.get('v') or 1) + 1
        base = x.get('base') or x['id']
        bl = x.get('bl') or x.get('label', '')
        nid = f'{base}-v{v}'
        nx = dict(x, id=nid, v=v, base=base, bl=bl, label=f'{bl} · версия {v} · исправлено', t=now_ms(), at=now_ms(), by='server', prev=x['id'])
        put_doc(c, {'login': 'server'}, 'xls', nid, nx)
        write_xlsx(c, nx)
        put_doc(c, {'login': 'server'}, 'xls', x['id'], dict(x, old=True))


def decide_fix(c, u, oid, yes):
    """CEO решает по исправлению: обе записи пары и отметка на исходной меняются вместе."""
    ts, who = now_ms(), u.get('name') or u['person']
    times = []
    for b in ops_ref(c, oid):
        if b.get('st') != 'fixwait':
            continue
        nb = dict(b)
        nb['st'] = (b.get('want') or 'ok') if yes else 'cancelled'
        nb.pop('want', None)
        nb['log'] = (b.get('log') or []) + [[ts, f"CEO {'утвердил' if yes else 'отклонил'} исправление: {who}"]]
        put_doc(c, u, 'op', b['id'], nb)
        times.append(int(b.get('t') or 0))
    orig = get_doc(c, 'op', oid)
    if orig:
        times.append(int(orig.get('t') or 0))
        if not yes:
            no = dict(orig)
            no.pop('fixedBy', None)
            no['log'] = (orig.get('log') or []) + [[ts, f'Исправление отклонено CEO ({who})']]
            put_doc(c, u, 'op', oid, no)
    if yes:
        regen_xls(c, times)


def fix_treasurer(c, me, did, b, old):
    """Финменеджер и подтверждённые записи. False — правило не про это."""
    if old and old.get('st') in ('ok', 'self'):
        # Подтверждённое напрямую не меняется: только отметка «исправлено», «получил» и запись в истории.
        nb = dict(old)
        if b.get('ack') and not old.get('ack') and old.get('who') == me and not old.get('fixedBy') and not old.get('rev'):
            nb['ack'] = True
        if b.get('lentAck') and not old.get('lentAck') and old.get('lentBy') == me and not old.get('fixedBy') and not old.get('rev'):
            nb['lentAck'] = True
        if b.get('clDone') and not old.get('clDone') and lent(old) and not old.get('fixedBy') and not old.get('rev'):
            nb['clDone'] = int(b['clDone']) if isinstance(b['clDone'], (int, float)) else now_ms()  # «Вернул сам»: займ у коллеги закрыт без сейфа
        fb = b.get('fixedBy')
        if fb and not old.get('fixedBy'):
            ref = get_doc(c, 'op', fb)
            if ref and (ref.get('fixOf') == did or ref.get('rev') == did):
                nb['fixedBy'] = fb
                nb.pop('fixReq', None)
        lg, ol = b.get('log'), old.get('log') or []
        if isinstance(lg, list) and len(lg) > len(ol) and lg[:len(ol)] == ol:
            nb['log'] = lg
        return nb
    if old or not (b.get('fixOf') or b.get('rev')):
        if not old:
            for k in FIX_KEYS:
                b.pop(k, None)
            if b.get('st') == 'fixwait':
                b['st'] = 'ok'
        return False
    oid = b.get('fixOf') or b.get('rev')
    orig = get_doc(c, 'op', oid)
    if not orig or orig.get('st') not in ('ok', 'self') or orig.get('rev') or orig.get('type') == 'open':
        return None
    key = 'rev' if b.get('rev') else 'fixOf'
    others = [x for x in ops_ref(c, oid) if x['id'] != did and x.get('st') != 'cancelled']
    if any(x.get(key) == oid for x in others):
        return None  # эту запись уже исправляют
    if orig.get('fixedBy') and orig['fixedBy'] not in [x['id'] for x in others]:
        return None
    if key == 'rev':
        b.pop('fixOf', None)
        b.update(type=orig.get('type'), who=orig.get('who'), via=orig.get('via'), ack=orig.get('ack', False), t=orig.get('t'), legacy=orig.get('legacy', False), lentBy=orig.get('lentBy'), lentAck=orig.get('lentAck', False), cl=orig.get('cl', False), lender=orig.get('lender'),
                 amt=[{'c': x['c'], 'a': -x['a']} for x in orig.get('amt') or []])
        for k in ('spent', 'pa'):
            if orig.get(k):
                b[k] = {'c': orig[k]['c'], 'a': -orig[k]['a']}
            else:
                b.pop(k, None)
    b.pop('fixedBy', None)
    need = in_report(c, int(orig.get('t') or 0)) or in_report(c, int(b.get('t') or 0)) or any(x.get('st') == 'fixwait' for x in others)
    want = b.get('st') if b.get('st') in ('ok', 'self') else (b.get('want') if b.get('want') in ('ok', 'self') else 'ok')
    if need:
        b.update(st='fixwait', want=want)
    else:
        b['st'] = want
        b.pop('want', None)
    return b


CN_TYPES = ('tel', 'wa', 'tg', 'imo', 'oth')


def clean_cn(v):
    """Контакты человека для вкладки «Связь»: телефон, WhatsApp, Telegram, imo, другое."""
    out = []
    for x in (v if isinstance(v, list) else [])[:12]:
        if isinstance(x, dict) and x.get('t') in CN_TYPES:
            out.append({'t': x['t'], 'v': str(x.get('v') or '')[:80], 'pin': bool(x.get('pin'))})
    return out


def clean_pcn(b, old):
    """Личная записная книжка «Связь»: только своя, новее сохранённой."""
    m = b.get('m') if isinstance(b.get('m'), dict) else {}
    out = {str(k)[:64]: clean_cn(v) for k, v in list(m.items())[:20]}
    return {'id': b.get('id'), 't': int(b.get('t') or 0), 'm': out}


ML_KEYS = ('ml', 'mlFrom', 'mlStart')


def clean_ml(b):
    """Месячный лимит (ставит CEO, 28.12): сколько $ в месяц, с какого месяца (ГГГГММ), стартовый баланс $."""
    try:
        ml = float(b.get('ml') or 0)
        fr = int(b.get('mlFrom') or 0)
        st = float(b.get('mlStart') or 0)
    except (TypeError, ValueError):
        return {k: None for k in ML_KEYS}
    if ml <= 0 or not (200001 <= fr <= 210012) or not (1 <= fr % 100 <= 12):
        return {k: None for k in ML_KEYS}
    return {'ml': round(ml, 2), 'mlFrom': fr, 'mlStart': round(st, 2)}


def ml_steps(ops, p, tmt_rate=None):
    """Месячный лимит по шагам, как в приложении: {id записи: (баланс до, баланс после)} и итоговый баланс на сейчас.
    1-го числа каждого месяца на баланс приходит лимит; «себе в долг» списывается (манаты — по курсу записи rk), «вернул долг» — прибавляется."""
    ml, fr, st = p.get('ml'), p.get('mlFrom'), float(p.get('mlStart') or 0)
    if not ml or not fr:
        return {}, None
    pid = p.get('id')
    start = int(datetime(fr // 100, fr % 100, 1, tzinfo=TZ).timestamp() * 1000)
    nxt = lambda ym: (ym // 100 + 1) * 100 + 1 if ym % 100 == 12 else ym + 1
    ymof = lambda t: (lambda d: d.year * 100 + d.month)(datetime.fromtimestamp(t / 1000, TZ))
    def owner(o):
        return o.get('via') if o.get('via') and o.get('via') != o.get('who') and not o.get('ack') else o.get('who')
    lst = sorted((o for o in ops if o.get('st') not in ('cancelled', 'fixwait') and owner(o) == pid and o.get('t', 0) >= start
                  and ((o.get('type') == 'take' and o.get('pur') == 'Личное') or o.get('type') == 'ret')), key=lambda o: o.get('t', 0))
    bal, ym, out = st + ml, fr, {}
    for o in lst:
        while ym < ymof(o.get('t', 0)):
            ym, bal = nxt(ym), bal + ml
        was = bal
        for x in o.get('amt') or []:
            k = 1.0 if x.get('c') == 'USD' else (o.get('rk') if x.get('c') == 'TMT' and o.get('rk') else (tmt_rate if x.get('c') == 'TMT' else None))
            if k:
                bal += float(x.get('a') or 0) / k
        out[o['id']] = (was, bal)
    cur = ymof(now_ms())
    if cur < fr:
        return out, st
    while ym < cur:
        ym, bal = nxt(ym), bal + ml
    return out, round(bal, 2)


def lent(o):
    """Займ у коллеги (сборка 42): деньги дал не сейф — сейф, журнал кассы и итоги отчётов его не видят."""
    return bool(o.get('lentBy') or o.get('cl'))


LENT_TYPES = ('take', 'sal', 'ceo')


def lent_ok(c, b, old, me):
    """«Занял у коллеги»: только деньги «из кассы»; коллега из Vault — живой человек и не сам взявший,
    или имя вписано руками (cl + lender); «да, я дал» ставит только коллега."""
    lb = b.get('lentBy')
    if b.get('cl'):
        b['cl'] = True
        if b.get('type') not in LENT_TYPES or not any(float(x.get('a') or 0) < 0 for x in b.get('amt') or [] if isinstance(x, dict)):
            return False
        if lb is None:
            nmv = str(b.get('lender') or '').strip()[:60]
            if not nmv:
                return False
            b['lender'] = nmv
            b.pop('lentAck', None)
            return not (old or {}).get('lentBy')
    else:
        b.pop('cl', None)
        if (old or {}).get('cl') and not b.get('rev'):
            return False
    if lb is None:
        b.pop('lentBy', None)
        b.pop('lentAck', None)
        return not (old or {}).get('lentBy') or bool(b.get('rev'))
    if not isinstance(lb, str) or b.get('type') not in LENT_TYPES or lb == b.get('who') or not get_doc(c, 'person', lb):
        return False
    if (old or {}).get('lentBy') not in (None, lb):
        return False
    if b.get('lentAck') and lb != me and not (old or {}).get('lentAck'):
        b['lentAck'] = False
    return True


def safe_balance(c):
    """Остаток сейфа по записям — как в приложении: все действующие записи, кроме старых долгов и «занял у коллеги»."""
    bal = {}
    for (body,) in c.execute("SELECT body FROM docs WHERE kind='op'"):
        o = json.loads(body)
        if o.get('st') in ('cancelled', 'fixwait') or o.get('legacy') or lent(o):
            continue
        for x in o.get('amt') or []:
            try:
                bal[x['c']] = bal.get(x['c'], 0) + float(x['a'])
            except (KeyError, TypeError, ValueError):
                pass
    return {k: round(v, 2) for k, v in bal.items()}


def allow(c, u, kind, did, b):
    """Что этот пользователь может записать. Возвращает тело для записи или None."""
    role, me = u['role'], u['person']
    old = get_doc(c, kind, did)
    if u.get('real'):
        return None  # режим проверки: только просмотр
    if kind == 'hand':
        return clean_hand(c, u, b, old) if did == 'main' else None
    if kind == 'pcn':
        if did != me or b.get('id') != me:
            return None
        if old and int(b.get('t') or 0) < int(old.get('t') or 0):
            return old  # старая копия из телефона не затирает свежую
        return clean_pcn(b, old)
    if kind == 'op' and old and old.get('st') == 'fixwait':
        # Исправление записи из отчёта: решает только CEO.
        if role != 'ceo' or b.get('st') not in ('ok', 'self', 'cancelled'):
            return None
        decide_fix(c, u, old.get('fixOf') or old.get('rev'), b.get('st') != 'cancelled')
        return get_doc(c, 'op', did)
    if kind == 'op' and role != 'treasurer' and (b.get('type') in ('loan', 'lret') or (old or {}).get('type') in ('loan', 'lret')):
        return None  # займ в кассу записывает только финансовый менеджер
    if role == 'treasurer' and kind == 'op':
        r = fix_treasurer(c, me, did, b, old)
        if r is not False:
            return r
    if role == 'treasurer' and kind in ('op', 'recount'):
        if kind == 'op' and old and old.get('st') == 'draft' and old.get('who') != me and b.get('st') in ('ok', 'self'):
            return None  # неоформленное подтвердить нельзя, только напомнить
        if kind == 'op' and b.get('ack') and b.get('who') != me and not (old or {}).get('ack'):
            b['ack'] = False  # «получил» ставит только получатель
        if kind == 'op' and not lent_ok(c, b, old, me):
            return None
        return b
    if kind == 'op' and old and old.get('lentBy') == me and old.get('who') != me and old.get('via') != me:
        # Коллега подтверждает «Да, я дал» (сейф был закрыт): меняется только отметка.
        nb = dict(old)
        if b.get('lentAck') and not old.get('lentAck') and not old.get('fixedBy') and not old.get('rev'):
            nb['lentAck'] = True
            nb['log'] = (old.get('log') or []) + [[now_ms(), f"{u.get('name') or me}: да, я дал"]]
        return nb
    if kind == 'op':
        # Получатель подтверждает «получил» (взяли для него): меняется только отметка.
        if old and old.get('who') == me and old.get('via') not in (None, me):
            nb = dict(old)
            if b.get('ack') and not old.get('ack') and not old.get('fixedBy') and not old.get('rev'):
                nb['ack'] = True
                nb['log'] = (old.get('log') or []) + [[now_ms(), f"{u.get('name') or me}: получил"]]
            return nb
        # Свою операцию пишет сам; «взял для другого» пишет взявший (via).
        mine = lambda d: d.get('who') == me or d.get('via') == me
        if not mine(b) or (old and not mine(old)):
            return None
        if b.get('via') not in (None, me) or (b.get('who') != me and b.get('via') != me):
            return None
        if b.get('ack') and b.get('who') != me:
            b['ack'] = (old or {}).get('ack', False)  # «получил» ставит только получатель
        if (old or {}).get('clDone'):
            b['clDone'] = old['clDone']
        else:
            b.pop('clDone', None)  # «Вернул сам» отмечает только финменеджер
        if not lent_ok(c, b, old, me):
            return None
        if old and old.get('st') in ('ok', 'self'):
            # Подтверждённое меняет только финансовый менеджер; автор может попросить исправить.
            if b.get('fixReq') and not old.get('fixReq') and not old.get('fixedBy') and not old.get('rev') and old.get('type') != 'open':
                nb = dict(old)
                nb['fixReq'] = str(b['fixReq'])[:300]
                nb['log'] = (old.get('log') or []) + [[now_ms(), f"{u.get('name') or me} просит исправить: {nb['fixReq']}"]]
                return nb
            return None
        if old and old.get('st') in DONE:
            return None
        for k in FIX_KEYS + ('fixReq',):
            if old and k in old:
                b[k] = old[k]
            else:
                b.pop(k, None)
        # Автор отменяет свою неподтверждённую заявку (остаётся в журнале).
        if b.get('st') == 'cancelled':
            if not old or old.get('st') not in ('pend', 'query', 'draft'):
                return None
            nb = dict(old)
            nb['st'] = 'cancelled'
            nb['log'] = (old.get('log') or []) + [[now_ms(), f"Отменил автор ({u.get('name') or me}): {str(b.get('why') or '')[:200]}"]]
            return nb
        # «Не оформлено» (диктофон): остаётся черновиком, пока автор не дооформит.
        b['st'] = 'draft' if b.get('st') == 'draft' and (not old or old.get('st') == 'draft') else 'pend'
        b['by'] = (old or {}).get('by', me)
        return b
    if kind == 'person':
        if role == 'admin':
            if 'cn' in b and int(b.get('cnT') or 0) >= int((old or {}).get('cnT') or 0):
                b['cn'] = clean_cn(b.get('cn'))  # контакты новее сохранённых
            else:
                b['cn'], b['cnT'] = (old or {}).get('cn', []), (old or {}).get('cnT', 0)  # старая копия карточки не затирает контакты
            if b.get('rights') in ROLES:
                c.execute('UPDATE users SET role=? WHERE person=?', (b['rights'], did))
            if old:
                b['lim'] = old.get('lim')  # лимиты, оклад и месячный лимит ставит только CEO
                b['sal'] = old.get('sal')
                for k in ML_KEYS:
                    b[k] = old.get(k)
                if did != me or not isinstance(b.get('rulesAck'), (int, float)):
                    b['rulesAck'] = old.get('rulesAck')  # «прочитал правила» ставит только сам человек
            else:
                # Утверждение CEO — по настройке администратора (по умолчанию не нужно).
                b['st'] = 'wait' if (get_doc(c, 'cfg', 'main') or {}).get('ceoApprove') else 'on'
                b.pop('lim', None)
                b.pop('sal', None)
                for k in ML_KEYS:
                    b.pop(k, None)
            return b
        if role == 'treasurer' and not old:
            # Финменеджер добавляет людей: всегда «Сотрудник», права выбирает администратор.
            b['rights'] = 'employee'
            b['st'] = 'wait' if (get_doc(c, 'cfg', 'main') or {}).get('ceoApprove') else 'on'
            b.pop('lim', None)
            b.pop('sal', None)
            for k in ML_KEYS:
                b.pop(k, None)
            b['cn'] = clean_cn(b.get('cn'))
            return b
        if not old:
            return None
        nb = dict(old)
        if did == me and 'cn' in b and int(b.get('cnT') or 0) >= int(old.get('cnT') or 0):
            nb['cn'], nb['cnT'] = clean_cn(b['cn']), int(b.get('cnT') or 0)  # свои контакты человек правит сам
        if did == me and isinstance(b.get('rulesAck'), (int, float)) and int(b['rulesAck']) > int(old.get('rulesAck') or 0):
            nb['rulesAck'] = min(int(b['rulesAck']), now_ms())  # «Правила кассы»: прочитал — отмечает только сам
        if role == 'ceo':
            if b.get('st') in ('on', 'off', 'rejected'):
                nb['st'] = b['st']
            nb['lim'] = b.get('lim')
            sal = b.get('sal')
            nb['sal'] = {'c': str(sal.get('c'))[:8], 'a': float(sal.get('a') or 0)} if isinstance(sal, dict) and float(sal.get('a') or 0) > 0 else None
            if 'ml' in b:  # старые версии приложения поле не знают — не затирать
                nb.update(clean_ml(b))
            return nb
        if role == 'treasurer':
            if old.get('st') in ('on', 'off') and b.get('st') in ('on', 'off'):
                nb['st'] = b['st']
            urow = c.execute('SELECT role FROM users WHERE person=?', (did,)).fetchone()
            if old.get('rights', 'employee') == 'employee' and not (urow and urow[0] != 'employee'):
                # имя и должность сотрудников; права не меняет
                if str(b.get('n') or '').strip():
                    nb['n'] = str(b['n']).strip()[:80]
                nb['r'] = str(b.get('r') or '')[:80]
            return nb
        return nb if did == me and ('cn' in b or 'rulesAck' in b) else None
    if kind == 'ticket':
        if role == 'admin':
            return b
        if b.get('who') != me or (old and old.get('who') != me):
            return None
        if old:  # автор не меняет статус и ответ
            b.update(st=old.get('st'), reply=old.get('reply'), log=old.get('log', b.get('log')))
        else:
            b['st'] = 'Отправлено'
        return b
    if kind == 'xls':
        if role == 'treasurer' and old and old.get('st') == 'wait' and b.get('st') == 'ok':
            nb = dict(old)
            nb.update(st='ok', at=now_ms(), by=me)
            return nb
        return None
    if kind == 'cfg':
        if did != 'main':
            return None
        if role == 'ceo':
            # CEO задаёт только учётный курс; остальное в настройках не трогает
            nb = dict(old or {})
            if isinstance(b.get('acct'), dict) or b.get('acct') is None:
                nb['acct'] = b.get('acct')
            return nb
        if role not in ('treasurer', 'admin'):
            return None
        if role != 'admin':
            b['ceoApprove'] = (old or {}).get('ceoApprove', False)  # эту настройку меняет только администратор
            b['upd'] = (old or {}).get('upd')  # частота обновлений — только администратор
            b['snow'] = (old or {}).get('snow')  # зимняя тема — только администратор (сборка 43)
            b['acct'] = (old or {}).get('acct')  # учётный курс — только CEO и администратор
        return b
    if kind == 'arch':
        return None  # архив меняется только через /api/arch/*
    if kind == 'report':
        if role == 'treasurer':
            return b
        if role == 'ceo' and old:
            nb = dict(old)
            if b.get('st') and b.get('st') != 'Отправлен':
                nb.update(st='Прочитан', rt=b.get('rt'))
            return nb
        return None
    return None


def visible(u, kind, b):
    role, me = u['role'], u['person']
    if kind == 'hand':
        return True  # кто сейчас менеджер — видят все
    if kind == 'pcn':
        return b.get('id') == me  # личная записная книжка видна только хозяину
    if role in ('treasurer', 'ceo', 'admin'):
        return True
    if kind == 'person':
        return True
    if kind == 'op':
        return b.get('who') == me or b.get('via') == me or b.get('lentBy') == me
    if kind == 'ticket':
        return b.get('who') == me
    return False


def put_doc(c, u, kind, did, b):
    s = next_seq(c)
    c.execute('INSERT INTO docs VALUES(?,?,?,?,?,?) ON CONFLICT(kind,id) DO UPDATE SET body=excluded.body, seq=excluded.seq, by=excluded.by, at=excluded.at',
              (kind, did, json.dumps(b, ensure_ascii=False), s, u['login'], now_ms()))


def api_sync(c, u, body):
    since = int(body.get('since', 0) or 0)
    docs = body.get('docs') or []
    if not isinstance(docs, list) or len(docs) > 5000:
        raise ApiError(400, 'Неверные данные')
    accepted, rejected = 0, []
    events = []
    has_ops = any(isinstance(d, dict) and d.get('kind') == 'op' for d in docs)
    bal0 = safe_balance(c) if has_ops else None
    for d in docs:
        kind, did, b = d.get('kind'), d.get('id'), d.get('body')
        if kind not in KINDS or not isinstance(did, str) or not did or not isinstance(b, dict):
            continue
        old = get_doc(c, kind, did)
        nb = allow(c, u, kind, did, b)
        if nb is None:
            rejected.append({'kind': kind, 'id': did})
            continue
        if kind == 'op' and u.get('dep') and nb != old:
            nb = {**nb, 'dep': u['dep']}  # действие замещающего помечено
        if nb != b or old != nb:
            put_doc(c, u, kind, did, nb)
        if kind == 'op' and u['role'] != 'treasurer' and old != nb:
            ev = push_event(old, nb)
            if ev:
                events.append((ev, nb, u))
        if kind == 'xls' and nb.get('st') == 'ok':
            write_xlsx(c, nb)
        accepted += 1
    if accepted or rejected:
        audit(c, u['login'], 'sync', f'{accepted} приняты, {len(rejected)} отклонены')
    if events:
        queue_push(c, events)
    bal = safe_balance(c)
    if bal0 is not None:
        went = {k: v for k, v in bal.items() if v < -0.004 and bal0.get(k, 0) >= -0.004}
        if went:
            audit(c, u['login'], 'minus', ', '.join(f'{k} {v:g}' for k, v in went.items()))
            queue_admin_push(c, went)
    rows = c.execute('SELECT kind,id,body,seq FROM docs WHERE seq>? ORDER BY seq LIMIT 20000', (since,)).fetchall()
    out = [{'kind': r[0], 'id': r[1], 'body': json.loads(r[2]), 'seq': r[3]} for r in rows]
    have = {(d['kind'], d['id']) for d in out}
    for rj in rejected:  # вернуть серверную версию, чтобы телефон откатил своё
        if (rj['kind'], rj['id']) not in have:
            b = get_doc(c, rj['kind'], rj['id'])
            if b is not None:
                out.append({'kind': rj['kind'], 'id': rj['id'], 'body': b, 'seq': 0})
    out = [d for d in out if visible(u, d['kind'], d['body'])]
    seq = int(c.execute("SELECT v FROM meta WHERE k='seq'").fetchone()[0])
    epoch = c.execute("SELECT v FROM meta WHERE k='epoch'").fetchone()[0]
    cfg = get_doc(c, 'cfg', 'main') or {}
    upd = cfg.get('upd')  # частота обновлений нужна всем, а настройки сотруднику не видны
    snow = cfg.get('snow')  # зимняя тема: включает администратор, видят все
    return {'seq': seq, 'epoch': epoch, 'accepted': accepted, 'rejected': rejected, 'user': u, 'docs': out, 'bal': bal, 'upd': upd, 'snow': snow}


PHOTO_ID = re.compile(r'^[A-Za-z0-9_-]{1,64}$')


def photo_path(did):
    if not PHOTO_ID.match(did or ''):
        raise ApiError(400, 'Неверный номер фото')
    d = os.path.join(DATA, 'photos')
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, did + '.jpg')


def photo_allowed(c, u, did):
    if u['role'] in ('treasurer', 'ceo', 'admin'):
        return True
    o = get_doc(c, 'op', did) or get_doc(c, 'ticket', did)
    return bool(o) and (o.get('who') == u['person'] or o.get('via') == u['person'])


def api_photo_put(c, u, body):
    did = body.get('id')
    path = photo_path(did)
    if not photo_allowed(c, u, did):
        raise ApiError(403, 'Нет доступа')
    data = base64.b64decode(body.get('data') or '', validate=True)
    if not data:
        raise ApiError(400, 'Неверное фото')
    if len(data) > MAX_PHOTO:
        raise ApiError(413, 'Фото слишком большое')
    with open(path + '.tmp', 'wb') as f:
        f.write(data)
    os.replace(path + '.tmp', path)
    return {'ok': True}


def api_photo_get(c, u, body):
    did = body.get('id')
    path = photo_path(did)
    if not photo_allowed(c, u, did):
        raise ApiError(403, 'Нет доступа')
    if not os.path.exists(path):
        raise ApiError(404, 'Фото ещё не загружено')
    with open(path, 'rb') as f:
        return {'data': base64.b64encode(f.read()).decode()}


# ---------------- отчёты Excel ----------------

TNAMES = {'open': 'Стартовый остаток', 'take': 'из кассы', 'put': 'в кассу', 'ret': 'вернул долг', 'rep': 'отчёт по подотчёту',
          'exch': 'Обмен', 'xfer': 'Передача из другой кассы', 'ceo': 'движение CEO', 'sal': 'зарплата',
          'loan': 'Займ в кассу', 'lret': 'Возврат займа'}
STN = {'ok': 'подтверждено', 'self': 'самоподтверждение', 'pend': 'ждёт', 'query': 'на уточнении', 'draft': 'не оформлено', 'cancelled': 'отменено', 'fixwait': 'исправление ждёт CEO'}
CURN = {'TMT': 'ман', 'USD': '$', 'RUB': '₽', 'EUR': '€'}
CURW = {'TMT': 'Манаты', 'USD': 'Доллары', 'RUB': 'Рубли', 'EUR': 'Евро'}


def _curs(ops):
    """Колонки валют (просьба Мердана 28.12): всегда «Манаты» и «Доллары», другие — только если были."""
    seen = {x.get('c') for o in ops for x in (o.get('amt') or []) + [o.get('spent') or {}, o.get('pa') or {}] if x.get('c')}
    return ['TMT', 'USD'] + sorted(c for c in seen if c not in ('TMT', 'USD'))


def _spread(curs, amts):
    """Суммы записи по колонкам валют: обмен — в двух колонках, пусто — где этой валюты нет."""
    m = {}
    for x in amts or []:
        if x.get('c'):
            m[x['c']] = m.get(x['c'], 0) + float(x.get('a') or 0)
    return [round(m[c], 2) if c in m else '' for c in curs]
PURN = {'Личное': 'себе в долг', 'Расход компании': 'расходы компании', 'Обмен': 'на обмен'}  # слова «В кассу / Из кассы» (сборка 33)
SRCN = {'Возврат': 'остаток с работы', 'Прочее': 'другое', 'Обмен': 'с обмена'}


def _col(i):
    s = ''
    i += 1
    while i:
        i, r = divmod(i - 1, 26)
        s = chr(65 + r) + s
    return s


LONG = 40  # длинный текст (сборка 42): дальше переносим на строки или даём ссылку на лист «Комментарии»


def _txtlen(v):
    return len(f'{v:,.0f}') if isinstance(v, (int, float)) and not isinstance(v, bool) else len(v.get('short', '')) if isinstance(v, dict) else len(str(v))


def _sheet_xml(rows):
    """Лист Excel. Длинный текст (сборка 42, утверждено 29.12): колонка шире, но не бесконечная (до 45),
    текст переносится на строки, высоту строки задаём сами — Excel на телефоне сам её не увеличивает.
    Ячейка-словарь {'short', 'link'} — короткий текст со ссылкой на другой лист ({'text', 'link'} — просто ссылка)."""
    out = ['<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
           '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><cols>']
    widths = []
    for i in range(max((len(r) for r in rows), default=1)):
        lens = [_txtlen(r[i]) for r in rows if i < len(r)]
        w = max(lens, default=8)
        width = min(45, max(10, w + 3)) if w > LONG else min(40, max(10, w + 3))
        widths.append(width)
        out.append(f'<col min="{i + 1}" max="{i + 1}" width="{width}" customWidth="1"/>')
    out.append('</cols><sheetData>')
    links = []
    for ri, r in enumerate(rows):
        lines = 1
        for ci, v in enumerate(r):
            if isinstance(v, str) and v:
                per = max(1, int(widths[ci] * 1.1) - 2)  # сколько букв влезает в строку при такой ширине
                n = sum(max(1, -(-len(part) // per)) for part in v.split('\n'))
                lines = max(lines, n)
        ht = f' ht="{min(409, 15 * lines + 3)}" customHeight="1"' if lines > 1 else ''
        out.append(f'<row r="{ri + 1}"{ht}>')
        for ci, v in enumerate(r):
            ref = f'{_col(ci)}{ri + 1}'
            # Всё по центру по горизонтали и вертикали, перенос текста, рамки (просьба Сердара 28.12); длинный текст — слева.
            # 0 текст · 1 заголовок · 2 целое · 3 дробное · 4 итог текст · 5 итог целое · 6 итог дробное · 7 длинный текст · 8 ссылка
            tot = bool(r) and r[0] in ('Итого', 'Стало', 'Месячный лимит', 'Должны коллегам')
            if isinstance(v, dict):
                links.append((ref, v['link']))
                out.append(f'<c r="{ref}" t="inlineStr" s="8"><is><t xml:space="preserve">{xesc(v.get("short") or v.get("text") or "")}</t></is></c>')
            elif isinstance(v, (int, float)) and not isinstance(v, bool):
                dec = abs(round(v, 2) - round(v)) > 0.004
                st = 1 if ri == 0 else (5 + dec if tot else 2 + dec)
                out.append(f'<c r="{ref}" s="{st}"><v>{round(v, 2)}</v></c>')
            else:
                st = 1 if ri == 0 else (4 if tot else (7 if len(str(v)) > LONG else 0))
                out.append(f'<c r="{ref}" t="inlineStr" s="{st}"><is><t xml:space="preserve">{xesc(str(v))}</t></is></c>')
        out.append('</row>')
    out.append('</sheetData>')
    if links:
        out.append('<hyperlinks>' + ''.join(f'<hyperlink ref="{ref}" location="{xesc(loc)}"/>' for ref, loc in links) + '</hyperlinks>')
    out.append('</worksheet>')
    return ''.join(out)


def long_links(sheets):
    """Вариант «Гиперссылка» (утверждено 29.12): длинный текст — начало и «полностью» → лист «Комментарии»,
    оттуда «← назад». Во всех листах, где бывает длинный текст."""
    com = [['Лист', 'Дата', 'Кто', 'Полностью', '']]
    out = []
    for name, rows in sheets:
        nr = []
        for ri, r in enumerate(rows):
            r = list(r)
            if ri > 0:
                for ci, v in enumerate(r):
                    if isinstance(v, str) and len(v) > LONG:
                        k = len(com) + 1
                        com.append([name, r[0] if r else '', r[1] if len(r) > 1 and isinstance(r[1], str) else '', v, {'text': '← назад', 'link': f"'{name}'!{_col(ci)}{ri + 1}"}])
                        r[ci] = {'short': v[:28].rstrip() + '… полностью', 'link': f"'Комментарии'!D{k}"}
            nr.append(r)
        out.append((name, nr))
    if len(com) > 1:
        out.append(('Комментарии', com))
    return out


def xlsx_bytes(sheets, long='wrap'):
    """Файл Excel без сторонних библиотек: [(имя листа, строки)]. long: 'wrap' — текст в ячейке, 'link' — ссылкой."""
    if long == 'link':
        sheets = long_links(sheets)
    import io
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
                   + ''.join(f'<Override PartName="/xl/worksheets/sheet{i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>' for i in range(len(sheets))) + '</Types>')
        z.writestr('_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>')
        z.writestr('xl/workbook.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
                   + ''.join(f'<sheet name="{xesc(n)}" sheetId="{i + 1}" r:id="rId{i + 1}"/>' for i, (n, _) in enumerate(sheets)) + '</sheets></workbook>')
        z.writestr('xl/_rels/workbook.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   + ''.join(f'<Relationship Id="rId{i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet{i + 1}.xml"/>' for i in range(len(sheets)))
                   + f'<Relationship Id="rId{len(sheets) + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>')
        z.writestr('xl/styles.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0"/><numFmt numFmtId="165" formatCode="#,##0.00"/></numFmts><fonts count="3"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font><font><u/><sz val="11"/><color rgb="FF1A5FB4"/><name val="Calibri"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFEEF1F5"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="2"><border/><border><left style="thin"><color rgb="FFC9CDD3"/></left><right style="thin"><color rgb="FFC9CDD3"/></right><top style="thin"><color rgb="FFC9CDD3"/></top><bottom style="thin"><color rgb="FFC9CDD3"/></bottom></border></borders><cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="9"><xf numFmtId="0" fontId="0" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="1" fillId="2" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="164" fontId="0" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="165" fontId="0" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="1" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="164" fontId="1" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="165" fontId="1" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="0" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="2" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf></cellXfs></styleSheet>')
        for i, (_, rows) in enumerate(sheets):
            z.writestr(f'xl/worksheets/sheet{i + 1}.xml', _sheet_xml(rows))
    return buf.getvalue()


def _fmt_t(t):
    return datetime.fromtimestamp(t / 1000, TZ).strftime('%d.%m.%Y %H:%M')


def report_sheets(c, s, e):
    ops = [b for (b,) in ((json.loads(r[0]),) for r in c.execute("SELECT body FROM docs WHERE kind='op'")) if b.get('st') not in ('cancelled', 'fixwait')]
    people = {b['id']: b for b in (json.loads(r[0]) for r in c.execute("SELECT body FROM docs WHERE kind='person'"))}
    nm = lambda i: (people.get(i) or {}).get('n') or ('Другая касса' if i == 'xsafe' else i)
    tr = (((get_doc(c, 'cfg', 'main') or {}).get('rates') or {}).get('TMT') or {}).get('v')
    mls = {pid: ml_steps(ops, p, tr) for pid, p in people.items() if p.get('ml')}  # месячные лимиты
    st, inn, out, end = {}, {}, {}, {}
    add = lambda m, k, a: m.__setitem__(k, m.get(k, 0) + a)
    for o in ops:
        t = o.get('t', 0)
        if t > e:
            continue
        if o.get('legacy') or lent(o):
            continue  # старый долг из прежнего учёта / займ у коллеги: сейф не менял
        for x in o.get('amt') or []:
            add(end, x['c'], x['a'])
            if t < s or o.get('type') == 'open':
                add(st, x['c'], x['a'])
            elif o.get('type') != 'exch':
                if o.get('retOf') and not o.get('rev'):
                    add(out, x['c'], x['a'])  # возврат остатка расхода — не приход, а уменьшение расхода
                else:
                    add(inn if x['a'] * (-1 if o.get('rev') else 1) > 0 else out, x['c'], x['a'])
    lst = sorted((o for o in ops if s <= o.get('t', 0) <= e and o.get('type') != 'open' and not lent(o)), key=lambda o: o.get('t', 0))  # займы у коллег — отдельный лист
    curs = _curs(lst + [{'amt': [{'c': k, 'a': 0} for k in end]}])
    cn = [CURW.get(k, k) for k in curs]
    summary = [[''] + cn] + [[name] + [round(m.get(k, 0), 2) for k in curs] for name, m in (('Было', st), ('Пришло', inn), ('Ушло', out), ('Стало', end))]
    live = {o['id'] for o in ops}
    byid = {o['id']: o for o in ops}
    dm = lambda t: datetime.fromtimestamp(t / 1000, TZ).strftime('%d.%m')
    rows = [['Дата', 'Кто', 'Операция'] + cn + ['Статус', 'Комментарий']]
    # Отдельно приходы и расходы (обращение Мердана 27.12): те же правила, что в «Сводке».
    in_rows = [['Дата', 'Кто', 'Откуда'] + cn + ['Комментарий', 'Статус']]
    out_rows = [['Дата', 'Кто', 'Зачем'] + cn + ['Комментарий', 'Статус']]
    in_tot, out_tot, op_tot = {}, {}, {}
    sub = lambda txt, a, c: ['', '', txt] + _spread(curs, [{'c': c, 'a': a}]) + ['', '']
    took, now = {}, now_ms()
    for o in lst:
        ty = o.get('type')
        what = TNAMES.get(ty, ty)
        if ty == 'take':
            what += ' · ' + PURN.get(o.get('pur') or '', o.get('pur') or '')
        if ty == 'put':
            what += ' · ' + SRCN.get(o.get('src') or '', o.get('src') or '')
        if ty == 'exch':
            what += ' у ' + (o.get('dealer') or '')
        if ty == 'ceo':
            what = 'CEO · ' + ('в кассу' if o.get('dir') == 'in' else 'из кассы') + ((' · ' + o['kind']) if o.get('kind') else '')
        if ty == 'loan':
            what += ' · у ' + (o.get('lender') or '') + ((' · договорился ' + o['agreed']) if o.get('agreed') else '')
        if ty == 'lret':
            ln = byid.get(o.get('loanOf') or '') or {}
            what += ' · ' + (nm(ln['lentBy']) if ln.get('lentBy') else (ln.get('lender') or '')) + ((' · займ у коллеги от ' if lent(ln) else ' · займ от ') + dm(ln.get('t', 0)) if ln else '')
            if o.get('leq'):
                what += f" · засчитано {round(abs(o['leq'].get('a', 0)), 2):g} {CURN.get(o['leq'].get('c'), o['leq'].get('c', ''))}"
        stp = (mls.get(o.get('via') if o.get('via') and o.get('via') != o.get('who') and not o.get('ack') else o.get('who')) or ({}, None))[0].get(o['id'])
        if stp and ty == 'take':
            took = stp[0] - stp[1]
            within = 0 if stp[0] <= 0 else min(stp[0], took)
            what += f' · месячный лимит: заработная плата {round(within, 2):g} $' + (f', долг сверх лимита {round(took - within, 2):g} $' if took - within > 0.004 else '')
        if o.get('minusWhy'):
            what += ' · больше остатка: ' + str(o['minusWhy'])[:120]
        if o.get('rev'):
            what = 'СТОРНО · ' + what
        if o.get('fixOf'):
            what += ' · исправление'
        link = byid.get(o.get('retOf') or o.get('xOf') or o.get('salOf') or '')
        if o.get('retOf') and link:
            what += ' · возврат остатка к расходу от ' + dm(link.get('t', 0))
        if o.get('xOf') and link:
            what += ' · с обмена (взял на обмен ' + dm(link.get('t', 0)) + ')'
        if o.get('salOf') and link:
            what += ' · сверх оклада к ЗП от ' + dm(link.get('t', 0))
        stt = STN.get(o.get('st'), o.get('st', ''))
        if o.get('fixedBy') and o['fixedBy'] in live:
            stt = 'исправлено'
        note = ' · '.join(x for x in (o.get('note', ''), ('причина: ' + o['fixWhy']) if o.get('fixWhy') else '') if x)
        amts = o.get('amt') or ([o['spent']] if o.get('spent') else [o['pa']] if o.get('pa') else [])
        rows.append([_fmt_t(o.get('t', 0)), nm(o.get('who', '')), what] + _spread(curs, amts) + [stt, note])
        if not o.get('legacy') and not lent(o):
            for x in o.get('amt') or []:
                add(op_tot, x.get('c'), x.get('a', 0))
        if ty != 'exch' and not lent(o):
            for x in o.get('amt') or []:
                a = x.get('a', 0)
                if not a:
                    continue
                inflow = not (o.get('retOf') and not o.get('rev')) and a * (-1 if o.get('rev') else 1) > 0
                (in_rows if inflow else out_rows).append([_fmt_t(o.get('t', 0)), nm(o.get('who', '')), what] + _spread(curs, [x]) + [note, stt])
                add(in_tot if inflow else out_tot, x.get('c'), a)
        for it in o.get('items') or []:
            rows.append(sub('  — ' + str(it.get('n', '')), float(it.get('a') or 0), (amts or [{}])[0].get('c')))
        if ty == 'take' and o.get('pur') == 'Расход компании' and o.get('items') and amts:
            cur = amts[0].get('c')
            took_a = abs(amts[0].get('a', 0))
            check = sum(float(it.get('a') or 0) for it in o['items'])
            rets = [r for r in ops if r.get('retOf') == o['id'] and not r.get('rev') and not (r.get('fixedBy') and r['fixedBy'] in live)]
            back = sum(abs(x.get('a', 0)) for r in rets for x in r.get('amt') or [])
            rows.append(sub('  по чеку', check, cur))
            for r in rets:
                for x in r.get('amt') or []:
                    rows.append(sub('  вернул остаток ' + dm(r.get('t', 0)), abs(x.get('a', 0)), cur))
            rows.append(sub('  расход компании', check, cur))
            left = took_a - check - back
            if left > 0.004:
                rows.append(sub('  остаток не вернули', round(left, 2), cur))
        if ty in ('take', 'sal'):
            for x in o.get('amt') or []:
                took.setdefault(o.get('who'), {})
                add(took[o.get('who')], x['c'], -x['a'])
    debt, adv = {}, {}
    for o in ops:
        w, ty = o.get('who'), o.get('type')
        for x in o.get('amt') or []:
            if (ty == 'take' and o.get('pur') == 'Личное') or ty == 'ret':
                add(debt.setdefault(w, {}), x['c'], -x['a'])
            if (ty == 'take' and o.get('pur') == 'Подотчёт') or ty == 'rep':
                add(adv.setdefault(w, {}), x['c'], -x['a'])
        if ty == 'rep' and o.get('spent'):
            add(adv.setdefault(w, {}), o['spent']['c'], -o['spent']['a'])
    for pid, (_, bal) in mls.items():
        debt[pid] = {'USD': -bal} if bal is not None and bal < -0.004 else {}  # месячный лимит: долг — только сверх баланса
    cells = lambda m: [round(m[k], 2) if abs((m or {}).get(k, 0)) > 0.004 else '' for k in curs] if m else [''] * len(curs)
    ppl = [['Имя'] + [f'Взял за период · {n}' for n in cn] + [f'Личный долг · {n}' for n in cn] + [f'Подотчёт · {n}' for n in cn]]
    ptot = [0.0] * (3 * len(curs))
    for pid in sorted(set(took) | set(debt) | set(adv), key=nm):
        r = [nm(pid)] + cells(took.get(pid)) + cells(debt.get(pid)) + cells(adv.get(pid))
        if any(v != '' for v in r[1:]):
            ppl.append(r)
            ptot = [a + (v if v != '' else 0) for a, v in zip(ptot, r[1:])]
    if len(ppl) > 1:
        ppl.append(['Итого'] + [round(v, 2) for v in ptot])
    if mls:
        # Месячные лимиты (ставит CEO): лимит, с какого месяца, баланс сейчас (плюс — остаток, минус — долг).
        ppl += [[], ['Месячный лимит', 'В месяц, $', 'Считаем с', 'Баланс сейчас, $']]
        for pid in sorted(mls, key=nm):
            p = people[pid]
            ppl.append([nm(pid), p.get('ml'), f"{p['mlFrom'] % 100:02d}.{p['mlFrom'] // 100}", mls[pid][1]])
    for r, tot, n in ((rows, op_tot, 2), (in_rows, in_tot, 2), (out_rows, out_tot, 2)):
        r.append(['Итого', '', ''] + [round(tot.get(k, 0), 2) for k in curs] + ['', ''])
    sheets = [('Сводка', summary), ('Операции', rows), ('В кассу', in_rows), ('Из кассы', out_rows), ('Люди', ppl)]
    loans = loan_rows(ops, live, e, nm, curs)
    if len(loans) > 1:
        sheets.append(('Займы', loans))
    cols = col_rows(ops, live, s, e, nm, curs)
    if len(cols) > 1:
        sheets.append(('Займы у коллег', cols))
    return sheets


def col_rows(ops, live, s, until, nm=lambda i: i, curs=('TMT', 'USD')):
    """Лист «Займы у коллег» (сборка 42): отдельно от кассы. Открытые на конец периода и взятые за период."""
    ok = lambda o: lent(o) and not o.get('rev') and o.get('st') not in ('cancelled', 'fixwait') and not (o.get('fixedBy') and o['fixedBy'] in live) and o.get('t', 0) <= until
    rows = [['Дата', 'Кто взял', 'У кого', 'На что'] + [CURW.get(k, k) for k in curs] + ['Статус', 'Комментарий']]
    tot = {}
    for ln in sorted((o for o in ops if ok(o)), key=lambda o: o.get('t', 0)):
        a = (ln.get('amt') or [{'c': '', 'a': 0}])[0]
        paid = 0.0
        for r in (o for o in ops if o.get('type') == 'lret' and o.get('loanOf') == ln['id'] and not o.get('rev') and o.get('st') not in ('cancelled', 'fixwait') and o.get('t', 0) <= until):
            x = (r.get('amt') or [{'c': '', 'a': 0}])[0]
            q = r.get('leq') if r.get('leq') and r['leq'].get('c') == a.get('c') else (x if x.get('c') == a.get('c') else {'a': 0})
            paid += abs(float(q.get('a') or 0))
        left = 0 if ln.get('clDone') and ln['clDone'] <= until else max(abs(float(a.get('a') or 0)) - paid, 0)
        if left <= 0.004 and ln.get('t', 0) < s:
            continue  # закрыт ещё до периода
        if left <= 0.004:
            stt = 'вернул сам' if ln.get('clDone') else 'вернули из сейфа'
        elif ln.get('lentBy') and not ln.get('lentAck'):
            stt = 'ждёт «Дал»'
        else:
            stt = 'не вернули' + (f" · осталось {left:,.2f}".rstrip('0').rstrip('.').replace(',', ' ') if paid > 0.004 else '')
            tot[a.get('c')] = tot.get(a.get('c'), 0) + left
        ty = ln.get('type')
        what = PURN.get(ln.get('pur') or '', ln.get('pur') or '') if ty == 'take' else ('Зарплата' if ty == 'sal' else 'CEO' if ty == 'ceo' else TNAMES.get(ty, ty))
        who = nm(ln.get('via') or ln.get('who', '')) if ty == 'ceo' and ln.get('via') else nm(ln.get('who', ''))
        lender = nm(ln['lentBy']) if ln.get('lentBy') else (ln.get('lender') or '')
        rows.append([_fmt_t(ln.get('t', 0)), who, lender, what] + _spread(curs, [{'c': a.get('c'), 'a': abs(float(a.get('a') or 0))}]) + [stt, ln.get('note', '')])
    if len(rows) > 1:
        rows.append(['Должны коллегам', '', '', ''] + [round(tot.get(k, 0), 2) for k in curs] + ['', ''])
    return rows


def loan_rows(ops, live, until, nm=lambda i: i, curs=('TMT', 'USD')):
    """Лист «Займы»: займы в кассу и возвраты отдельными строками, остаток на конец периода."""
    ok = lambda o: not o.get('rev') and not (o.get('fixedBy') and o['fixedBy'] in live) and o.get('t', 0) <= until
    rows = [['Дата', 'У кого заняли', 'Кто договорился', 'Займ / возврат'] + [CURW.get(k, k) for k in curs] + ['Срок', 'Осталось вернуть']]
    k0 = 4 + len(curs) + 1  # колонка «Осталось вернуть»
    for ln in sorted((o for o in ops if o.get('type') == 'loan' and ok(o)), key=lambda o: o.get('t', 0)):
        a = (ln.get('amt') or [{'c': '', 'a': 0}])[0]
        due = datetime.fromtimestamp(ln['due'] / 1000, TZ).strftime('%d.%m.%Y') if ln.get('due') else 'без срока'
        if True:
            rows.append([_fmt_t(ln.get('t', 0)), ln.get('lender', ''), ln.get('agreed', ''), 'займ'] + _spread(curs, [{'c': a.get('c'), 'a': abs(a.get('a', 0))}]) + [due, ''])
        paid = 0.0
        for r in sorted((o for o in ops if o.get('type') == 'lret' and o.get('loanOf') == ln['id'] and ok(o)), key=lambda o: o.get('t', 0)):
            x = (r.get('amt') or [{'c': '', 'a': 0}])[0]
            q = r.get('leq') if r.get('leq') and r['leq'].get('c') == a.get('c') else (x if x.get('c') == a.get('c') else {'a': 0})
            paid += abs(float(q.get('a') or 0))
            rows.append([_fmt_t(r.get('t', 0)), '', '', 'возврат'] + _spread(curs, [{'c': x.get('c'), 'a': abs(x.get('a', 0))}]) + ['', ''])
        left = round(max(abs(a.get('a', 0)) - paid, 0), 2)
        rows[-1][k0] = f"{left:,.2f}".rstrip('0').rstrip('.').replace(',', ' ') + ' ' + CURN.get(a.get('c'), a.get('c', ''))
    return rows


def xls_path(did):
    if not PHOTO_ID.match(did or ''):
        raise ApiError(400, 'Неверный номер отчёта')
    d = os.path.join(DATA, 'xlsx')
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, did + '.xlsx')


def write_xlsx(c, doc):
    path = xls_path(doc['id'])
    if not os.path.exists(path):
        with open(path + '.tmp', 'wb') as f:
            f.write(xlsx_bytes(report_sheets(c, doc['s'], doc['e'])))
        os.replace(path + '.tmp', path)


def _ms(d):
    return int(d.timestamp() * 1000)


def due_periods(cfg, now=None):
    """Какие отчёты пора собрать: последний закончившийся период каждого включённого вида."""
    a = (cfg or {}).get('auto') or {'w': True, 'm': True, 'q': True, 'y': True}
    n = now or datetime.now(TZ)
    today = n.replace(hour=0, minute=0, second=0, microsecond=0)
    out = []
    if a.get('d'):
        s = today - timedelta(days=1)
        out.append(('d', 'День ' + s.strftime('%d.%m.%Y'), s, today))
    if a.get('w') and (n.weekday() > 0 or n.hour >= 9):
        mon = today - timedelta(days=today.weekday())
        s = mon - timedelta(days=7)
        out.append(('w', f"Неделя {s.strftime('%d.%m')}–{(mon - timedelta(days=1)).strftime('%d.%m.%Y')}", s, mon))
    m0 = today.replace(day=1)
    if a.get('m'):
        s = (m0 - timedelta(days=1)).replace(day=1)
        out.append(('m', 'Месяц ' + s.strftime('%m.%Y'), s, m0))
    q0 = m0.replace(month=(m0.month - 1) // 3 * 3 + 1)
    if a.get('q'):
        s = (q0 - timedelta(days=1)).replace(day=1)
        s = s.replace(month=(s.month - 1) // 3 * 3 + 1)
        out.append(('q', f"{(s.month - 1) // 3 + 1} квартал {s.year}", s, q0))
    h0 = m0.replace(month=1 if m0.month <= 6 else 7)
    if a.get('h'):
        s = (h0 - timedelta(days=1)).replace(day=1)
        s = s.replace(month=1 if s.month <= 6 else 7)
        out.append(('h', f"{1 if s.month == 1 else 2} полугодие {s.year}", s, h0))
    y0 = m0.replace(month=1)
    if a.get('y'):
        s = y0.replace(year=y0.year - 1)
        out.append(('y', f"{s.year} год", s, y0))
    if a.get('cu'):
        try:
            n_days = max(1, int(a.get('cn') or 1))
            hh, mm = (a.get('ct') or '09:00').split(':')
            start = datetime.strptime(a.get('cf'), '%Y-%m-%d').replace(tzinfo=TZ, hour=int(hh), minute=int(mm))
            k = int((n - start).total_seconds() // (n_days * 86400))
            if k >= 1:
                e = start + timedelta(days=k * n_days)
                s = e - timedelta(days=n_days)
                out.append(('c', f"Свой период {s.strftime('%d.%m')}–{(e - timedelta(minutes=1)).strftime('%d.%m.%Y')}", s, e))
        except (ValueError, TypeError):
            pass
    return [(k, label, _ms(s), _ms(e) - 1) for k, label, s, e in out]


def make_due(c):
    cfg = get_doc(c, 'cfg', 'main') or {}
    for k, label, s, e in due_periods(cfg):
        did = f"{k}-{datetime.fromtimestamp(s / 1000, TZ).strftime('%Y%m%d')}-{datetime.fromtimestamp(e / 1000, TZ).strftime('%Y%m%d')}"
        if get_doc(c, 'xls', did) is None:
            put_doc(c, {'login': 'server'}, 'xls', did, {'id': did, 'kind': k, 'label': label, 's': s, 'e': e, 'st': 'wait', 't': now_ms()})


def _scheduler():
    while True:
        try:
            with _lock, db() as c:
                make_due(c)
        except Exception as e:  # не роняем сервер
            sys.stderr.write(f'scheduler: {e!r}\n')
        time.sleep(600)


def api_xls_make(c, u, body):
    """Разовый отчёт за любые даты (финменеджер): сразу готов, без утверждения."""
    if u['role'] != 'treasurer' or u.get('real'):
        raise ApiError(403, 'Только финансовый менеджер')
    s, e = int(body.get('s', 0)), int(body.get('e', 0))
    if not s or not e or e < s:
        raise ApiError(400, 'Неверный период')
    did = f"r-{datetime.fromtimestamp(s / 1000, TZ).strftime('%Y%m%d')}-{datetime.fromtimestamp(e / 1000, TZ).strftime('%Y%m%d')}-{secrets.token_hex(2)}"
    doc = {'id': did, 'kind': 'r', 'label': f"Выгрузка {datetime.fromtimestamp(s / 1000, TZ).strftime('%d.%m.%Y')}–{datetime.fromtimestamp(e / 1000, TZ).strftime('%d.%m.%Y')}",
           's': s, 'e': e, 'st': 'ok', 't': now_ms(), 'at': now_ms(), 'by': u['person']}
    put_doc(c, u, 'xls', did, doc)
    write_xlsx(c, doc)
    return {'id': did}


def api_xls_get(c, u, body):
    if u['role'] not in ('treasurer', 'ceo'):
        raise ApiError(403, 'Нет доступа')
    did = str(body.get('id', ''))
    doc = get_doc(c, 'xls', did)
    if not doc or doc.get('st') != 'ok':
        raise ApiError(404, 'Отчёт ещё не утверждён')
    name = f"Vault_{doc.get('label', did)}.xlsx".replace(' ', '_').replace('/', '-')
    if body.get('long') == 'link':
        return {'name': name, 'data': base64.b64encode(xlsx_bytes(report_sheets(c, doc['s'], doc['e']), 'link')).decode()}
    write_xlsx(c, doc)
    with open(xls_path(did), 'rb') as f:
        return {'name': name, 'data': base64.b64encode(f.read()).decode()}


def new_code():
    return f'{secrets.randbelow(10**6):06d}'


def set_user(c, login, name, role, person):
    pin, salt = new_code(), secrets.token_hex(16)
    c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,1,?) ON CONFLICT(login) DO UPDATE SET name=excluded.name, role=excluded.role, person=excluded.person, salt=excluded.salt, hash=excluded.hash, active=1',
              (login, name, role, person, salt, pin_hash(pin, salt), now_ms()))
    c.execute('DELETE FROM tokens WHERE login=?', (login,))
    return pin


def api_adduser(c, u, body):
    """Администратор выдаёт вход (или новый код) человеку из списка."""
    if u['role'] != 'admin':
        raise ApiError(403, 'Только администратор')
    person = str(body.get('person', ''))
    login = re.sub(r'[^a-z0-9_]', '', str(body.get('login', '')).strip().lower())
    p = get_doc(c, 'person', person)
    if not p or not login:
        raise ApiError(400, 'Нужны человек и логин')
    other = c.execute('SELECT person FROM users WHERE login=?', (login,)).fetchone()
    if other and other[0] != person:
        raise ApiError(409, 'Такой логин уже занят')
    role = p.get('rights') if p.get('rights') in ROLES else 'employee'
    pin = set_user(c, login, p.get('n', login), role, person)
    audit(c, u['login'], 'adduser', login)
    return {'login': login, 'code': pin}


INV_ABC = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'


def api_invite(c, u, body):
    """Администратор приглашает человека: одноразовый код на 48 часов. Свой код входа человек задаёт сам."""
    if u['role'] not in ('admin', 'treasurer') or u.get('real'):
        raise ApiError(403, 'Только администратор или финансовый менеджер')
    person = str(body.get('person', ''))
    p = get_doc(c, 'person', person)
    if not p:
        raise ApiError(400, 'Нет такого человека')
    urow = c.execute('SELECT role FROM users WHERE person=?', (person,)).fetchone()
    if u['role'] == 'treasurer' and (p.get('rights', 'employee') != 'employee' or (urow and urow[0] != 'employee')):
        raise ApiError(403, 'Приглашать можно только сотрудников')
    if body.get('revoke'):
        c.execute('UPDATE invites SET used=1 WHERE person=? AND used=0', (person,))
        audit(c, u['login'], 'invite_revoke', person)
        return {'ok': True}
    login = re.sub(r'[^a-z0-9_]', '', str(body.get('login', '')).strip().lower())
    if not login:
        row = c.execute('SELECT login FROM users WHERE person=?', (person,)).fetchone()
        login = row[0] if row else ''
    if not login:
        raise ApiError(400, 'Нужен логин')
    other = c.execute('SELECT person FROM users WHERE login=?', (login,)).fetchone()
    if other and other[0] != person:
        raise ApiError(409, 'Такой логин уже занят')
    if not other:
        role = p.get('rights') if p.get('rights') in ROLES else 'employee'
        set_user(c, login, p.get('n', login), role, person)  # код никто не знает — человек задаст свой
    c.execute('UPDATE invites SET used=1 WHERE person=? AND used=0', (person,))
    code = ''.join(secrets.choice(INV_ABC) for _ in range(8))
    c.execute('INSERT INTO invites VALUES(?,?,?,?,0)', (tok_hash(code), login, person, now_ms() + 48 * 3600 * 1000))
    audit(c, u['login'], 'invite', login)
    return {'login': login, 'invite': code[:4] + '-' + code[4:], 'exp': now_ms() + 48 * 3600 * 1000}


def api_invite_use(c, body, ip):
    """Вход по приглашению: код приглашения + свой новый 6-значный код."""
    f = _fails.get(ip)
    if f and f[0] >= 8 and time.time() - f[1] < 900:
        raise ApiError(429, 'Слишком много попыток. Подождите 15 минут')
    code = re.sub(r'[^A-Z0-9]', '', str(body.get('invite', '')).upper())
    pin = str(body.get('pin', ''))
    if not re.fullmatch(r'\d{6}', pin):
        raise ApiError(400, 'Новый код — ровно 6 цифр')
    row = c.execute('SELECT login, person, exp, used FROM invites WHERE token=?', (tok_hash(code),)).fetchone()
    if not row or row[3] or row[2] < now_ms():
        if not f or time.time() - f[1] >= 900:
            _fails[ip] = [1, time.time()]
        else:
            f[0] += 1
        audit(c, '?', 'invite_fail', ip)
        c.commit()
        raise ApiError(403, 'Приглашение не найдено, уже использовано или истекло')
    _fails.pop(ip, None)
    salt = secrets.token_hex(16)
    c.execute('UPDATE users SET salt=?, hash=?, active=1 WHERE login=?', (salt, pin_hash(pin, salt), row[0]))
    c.execute('UPDATE invites SET used=1 WHERE token=?', (tok_hash(code),))
    audit(c, row[0], 'invite_use', ip)
    return api_login(c, {'login': row[0], 'pin': pin}, ip)


def _arch_path(did, name=''):
    if not PHOTO_ID.match(did or ''):
        raise ApiError(400, 'Неверный номер файла')
    d = os.path.join(DATA, 'archive')
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, did + '.bin')


def api_arch(c, u, path, body):
    """Архив до Vault: старые файлы (Excel, PDF, фото). В учёт не попадают."""
    if path == '/api/arch/put':
        if u['role'] != 'treasurer':
            raise ApiError(403, 'Загружает финансовый менеджер')
        data = base64.b64decode(body.get('data') or '', validate=True)
        if not data:
            raise ApiError(400, 'Пустой файл')
        if len(data) > MAX_ARCH:
            raise ApiError(413, 'Файл больше 20 МБ')
        did = 'a' + secrets.token_hex(6)
        with open(_arch_path(did), 'wb') as f:
            f.write(data)
        name = re.sub(r'[\\/\x00-\x1f]', '_', str(body.get('name') or 'file'))[:120]
        doc = {'id': did, 'label': str(body.get('label') or name)[:120], 'name': name, 'size': len(data), 't': now_ms(), 'by': u['person']}
        put_doc(c, u, 'arch', did, doc)
        audit(c, u['login'], 'arch_put', name)
        return {'id': did}
    did = str(body.get('id', ''))
    doc = get_doc(c, 'arch', did)
    if not doc or doc.get('del'):
        raise ApiError(404, 'Файла нет')
    if path == '/api/arch/get':
        if u['role'] not in ('treasurer', 'ceo'):
            raise ApiError(403, 'Нет доступа')
        with open(_arch_path(did), 'rb') as f:
            return {'name': doc['name'], 'data': base64.b64encode(f.read()).decode()}
    if path == '/api/arch/del':
        own = u['role'] == 'treasurer' and doc.get('by') == u['person'] and now_ms() - doc.get('t', 0) < 86400000
        if not own and not (u['role'] == 'admin' and not u.get('real')):
            raise ApiError(403, 'Удалить может автор в течение суток или администратор')
        try:
            os.remove(_arch_path(did))
        except OSError:
            pass
        put_doc(c, u, 'arch', did, {**doc, 'del': True})
        audit(c, u['login'], 'arch_del', doc.get('name', ''))
        return {'ok': True}
    raise ApiError(404, 'Нет такого адреса')


def api_users(c, u):
    if u['role'] not in ('admin', 'ceo', 'treasurer'):
        raise ApiError(403, 'Нет доступа')
    rows = c.execute('SELECT u.login,u.person,u.role,u.active,MAX(t.last) FROM users u LEFT JOIN tokens t ON t.login=u.login GROUP BY u.login ORDER BY u.login').fetchall()
    n = now_ms()
    out = []
    for r in rows:
        x = {'login': r[0], 'person': r[1], 'role': r[2], 'active': bool(r[3])}
        if u['role'] == 'admin':  # кто когда был на связи — только администратору
            x['ago'] = None if r[4] is None else max(0, (n - r[4]) // 1000)
        out.append(x)
    return {'users': out}


def api_online(c, u):
    """Кто из CEO, менеджеров и администраторов на связи (за последние 2 минуты). Видят все."""
    rows = c.execute("SELECT u.person, MAX(t.last) FROM users u LEFT JOIN tokens t ON t.login=u.login "
                     "WHERE u.active=1 AND u.role IN ('ceo','treasurer','admin') GROUP BY u.person").fetchall()
    n = now_ms()
    return {'on': sorted(r[0] for r in rows if r[1] is not None and n - r[1] < 120000)}


# ---------------- уведомления (Firebase, только менеджеру) ----------------

FCM_KEY = os.path.join(DATA, 'fcm-key.json')
_fcm = {'tok': None, 'exp': 0}
PUSH_TXT = {
    'new': {'ru': 'Новая заявка', 'en': 'New request', 'tk': 'Täze ýüztutma', 'uz': 'Yangi so‘rov'},
    'answer': {'ru': 'Ответ на ваш вопрос', 'en': 'Answer to your question', 'tk': 'Soragyňyza jogap', 'uz': 'Savolingizga javob'},
    'fix': {'ru': 'Просьба исправить', 'en': 'Correction request', 'tk': 'Düzetmek haýyşy', 'uz': 'Tuzatish so‘rovi'},
    'minus': {'ru': 'Остаток ушёл в минус', 'en': 'Safe balance went negative', 'tk': 'Galyndy minusa geçdi', 'uz': 'Qoldiq minusga tushdi'},
}
CUR_WORD = {'TMT': {'ru': 'Манаты', 'en': 'Manats', 'tk': 'Manat', 'uz': 'Manat'}, 'USD': {'ru': 'Доллары', 'en': 'Dollars', 'tk': 'Dollar', 'uz': 'Dollar'}}


def queue_admin_push(c, went):
    """Остаток ушёл в минус — уведомление администраторам. На экране блокировки текст скрыт."""
    if not os.path.exists(FCM_KEY):
        return
    adm = {r[0] for r in c.execute("SELECT person FROM users WHERE role='admin' AND active=1")}
    sym = {'USD': '$', 'TMT': 'ман', 'RUB': '₽', 'EUR': '€'}
    msgs = []
    for tok, person, lang in c.execute('SELECT token, person, lang FROM push').fetchall():
        if person not in adm:
            continue
        title = PUSH_TXT['minus'].get(lang) or PUSH_TXT['minus']['ru']
        body = ' · '.join(f"{(CUR_WORD.get(k) or {}).get(lang) or (CUR_WORD.get(k) or {}).get('ru') or k}: −{abs(v):,.0f} {sym.get(k, k)}".replace(',', ' ') for k, v in sorted(went.items()))
        msgs.append((tok, title, body, '', True))
    if msgs:
        threading.Thread(target=_push_send, args=(msgs,), daemon=True).start()


def push_event(old, nb):
    """Какое из трёх событий для менеджера случилось с записью (или None)."""
    old = old or {}
    if nb.get('fixReq') and not old.get('fixReq'):
        return 'fix'
    if nb.get('st') == 'pend' and old.get('st') == 'query':
        return 'answer'
    if nb.get('st') == 'pend' and old.get('st') in (None, 'draft'):
        return 'new'
    return None


def _amt_txt(op):
    sym = {'USD': '$', 'TMT': 'ман', 'RUB': '₽', 'EUR': '€'}
    out = []
    for a in op.get('amt') or []:
        try:
            v = float(a.get('a') or 0)
        except (TypeError, ValueError):
            continue
        out.append(f"{v:,.0f}".replace(',', ' ') + ' ' + sym.get(a.get('c'), a.get('c') or ''))
    return ', '.join(out)


def queue_push(c, events):
    """Собрать сообщения менеджерам и отправить в фоне (запрос не ждёт Google)."""
    mgr = managers(c)
    if not mgr or not os.path.exists(FCM_KEY):
        return
    rows = c.execute('SELECT token, person, lang FROM push').fetchall()
    msgs = []
    for ev, op, u in events:
        for tok, person, lang in rows:
            if person not in mgr or person == u['person']:
                continue
            title = PUSH_TXT[ev].get(lang) or PUSH_TXT[ev]['ru']
            body = ' · '.join(x for x in (u.get('name') or '', _amt_txt(op), str(op.get('note') or '')[:60]) if x)
            msgs.append((tok, title, body, str(op.get('id') or '')))
    if msgs:
        threading.Thread(target=_push_send, args=(msgs,), daemon=True).start()


def _b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b'=').decode()


def _fcm_token(key):
    if _fcm['tok'] and time.time() < _fcm['exp'] - 60:
        return _fcm['tok']
    now = int(time.time())
    head = _b64u(json.dumps({'alg': 'RS256', 'typ': 'JWT'}).encode())
    claim = _b64u(json.dumps({'iss': key['client_email'], 'scope': 'https://www.googleapis.com/auth/firebase.messaging',
                              'aud': 'https://oauth2.googleapis.com/token', 'iat': now, 'exp': now + 3600}).encode())
    pem = os.path.join(DATA, 'fcm-key.pem')
    if not os.path.exists(pem):
        fd = os.open(pem, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, 'w') as f:
            f.write(key['private_key'])
    sig = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', pem], input=f'{head}.{claim}'.encode(),
                         capture_output=True, check=True, timeout=20).stdout
    data = urllib.parse.urlencode({'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                                   'assertion': f'{head}.{claim}.{_b64u(sig)}'}).encode()
    with urllib.request.urlopen(urllib.request.Request('https://oauth2.googleapis.com/token', data=data), timeout=20) as r:
        j = json.loads(r.read())
    _fcm.update(tok=j['access_token'], exp=time.time() + int(j.get('expires_in', 3600)))
    return _fcm['tok']


def _push_send(msgs):
    try:
        with open(FCM_KEY) as f:
            key = json.load(f)
        tok = _fcm_token(key)
    except Exception as e:
        sys.stderr.write(f'push: нет доступа к Firebase: {e!r}\n')
        return
    url = f"https://fcm.googleapis.com/v1/projects/{key['project_id']}/messages:send"
    dead = []
    for m in msgs:
        device, title, body, oid = m[:4]
        an = {'channel_id': 'requests', 'tag': oid or None}
        if len(m) > 4 and m[4]:
            an['visibility'] = 'PRIVATE'  # на экране блокировки — без суммы
        msg = {'message': {'token': device, 'notification': {'title': title, 'body': body[:180]},
                           'data': {'op': oid},
                           'android': {'priority': 'high', 'notification': an}}}
        req = urllib.request.Request(url, data=json.dumps(msg).encode(), method='POST',
                                     headers={'Authorization': f'Bearer {tok}', 'Content-Type': 'application/json'})
        try:
            urllib.request.urlopen(req, timeout=20).read()
        except urllib.error.HTTPError as e:
            if e.code in (400, 404):
                dead.append(device)  # телефон удалил приложение или сменил токен
            sys.stderr.write(f'push: {e.code}\n')
        except Exception as e:
            sys.stderr.write(f'push: {e!r}\n')
    if dead:
        try:
            with _lock, db() as c:
                c.executemany('DELETE FROM push WHERE token=?', [(d,) for d in dead])
        except Exception:
            pass


def api_push_reg(c, u, body):
    """Телефон сообщает свой адрес для уведомлений. В режиме проверки не записываем."""
    if u.get('real'):
        return {'ok': False}
    tok = str(body.get('token', '')).strip()
    if not tok or len(tok) > 400:
        raise ApiError(400, 'Неверный адрес уведомлений')
    lang = str(body.get('lang', 'ru'))[:2]
    login = u['login']
    if body.get('off'):
        c.execute('DELETE FROM push WHERE token=?', (tok,))
        return {'ok': True}
    c.execute('DELETE FROM push WHERE login=? AND token<>?', (login, tok))  # один телефон на вход
    c.execute('INSERT INTO push VALUES(?,?,?,?,?) ON CONFLICT(token) DO UPDATE SET login=excluded.login, person=excluded.person, lang=excluded.lang, at=excluded.at',
              (tok, login, u['person'], lang, now_ms()))
    return {'ok': True}


def api_crash(c, u, body):
    """Телефон присылает текст последнего падения приложения (для коннектора Claude)."""
    if u.get('real'):
        return {'ok': False}
    text = str(body.get('text') or '')[:8000]
    if not text.strip():
        raise ApiError(400, 'Пустой текст')
    c.execute('INSERT INTO crashes VALUES(?,?,?,?)', (now_ms(), u['login'], str(body.get('build') or '')[:20], text))
    c.execute('DELETE FROM crashes WHERE rowid NOT IN (SELECT rowid FROM crashes ORDER BY at DESC LIMIT 500)')
    return {'ok': True}


MCP_STATE = os.path.join(DATA, 'mcp-state')


TRAIN_ROLES = ('employee', 'treasurer', 'ceo', 'admin')


def api_trainer(c, u, body):
    """Тренажёр (идёт в демо): человек присылает только итог задания; администратор видит, кто прошёл.
    В учёт ничего не попадает: отдельная таблица, документы не меняются."""
    if body.get('list'):
        if u['role'] != 'admin':
            raise ApiError(403, 'Только администратор')
        rows = c.execute('SELECT at, person, role, task, ok FROM trainer ORDER BY at DESC LIMIT 5000').fetchall()
        return {'rows': [{'t': a, 'p': p, 'role': r, 'task': t, 'ok': bool(k)} for a, p, r, t, k in rows]}
    if u.get('real'):
        raise ApiError(403, 'Режим проверки: только просмотр')
    task = str(body.get('task') or '')[:16]
    role = body.get('role')
    if not task or not task.replace('_', '').isalnum() or role not in TRAIN_ROLES:
        raise ApiError(400, 'Неверные данные')
    n = c.execute('SELECT COUNT(*) FROM trainer WHERE person=? AND at>?', (u['person'], now_ms() - 24 * 3600 * 1000)).fetchone()[0]
    if n >= 500:
        raise ApiError(429, 'Слишком часто')
    c.execute('INSERT INTO trainer VALUES(?,?,?,?,?)', (now_ms(), u['person'], role, task, 1 if body.get('ok') else 0))
    return {'ok': True}


def api_mcp(c, u, body):
    """Коннектор для Claude: ссылка, включён ли, последний запрос. Только администратор."""
    if u['role'] != 'admin' or u.get('real'):
        raise ApiError(403, 'Только администратор')
    os.makedirs(MCP_STATE, exist_ok=True)
    off = os.path.join(MCP_STATE, 'off')
    if 'on' in body:
        if body.get('on'):
            if os.path.exists(off):
                os.remove(off)
        else:
            open(off, 'w').close()
        audit(c, u['login'], 'mcp', 'on' if body.get('on') else 'off')
    def rd(name):
        try:
            with open(os.path.join(DATA, name)) as f:
                return f.read().strip()
        except OSError:
            return ''
    last = rd('mcp-state/last')
    url = rd('mcp-url')
    return {'ready': bool(url), 'on': not os.path.exists(off), 'url': url, 'last': int(last) if last.isdigit() else 0}


def api_backup_get(c, u):
    """Копия всей базы для телефона администратора."""
    if u['role'] != 'admin' or u.get('real'):
        raise ApiError(403, 'Только администратор')
    c.commit()
    mem = sqlite3.connect(':memory:')
    c.backup(mem)
    tmp = os.path.join(DATA, f'.dl-{secrets.token_hex(4)}.db')
    try:
        out = sqlite3.connect(tmp)
        mem.backup(out)
        out.close()
        with open(tmp, 'rb') as f:
            data = f.read()
    finally:
        mem.close()
        try:
            os.remove(tmp)
        except OSError:
            pass
    if len(data) > MAX_BODY:
        raise ApiError(413, 'База слишком большая для телефона')
    audit(c, u['login'], 'backup_get', str(len(data)))
    name = datetime.now(TZ).strftime('vault-%Y-%m-%d.db')
    return {'name': name, 'data': base64.b64encode(data).decode()}


def wipe(c):
    """Сброс учёта: операции, пересчёты, отчёты, обращения, фото. Люди, входы, «Связь», архив и замена должности остаются."""
    c.execute("DELETE FROM docs WHERE kind NOT IN ('person', 'cfg', 'arch', 'pcn', 'hand')")  # архив до Vault и записные книжки не трогаем
    import shutil
    shutil.rmtree(os.path.join(DATA, 'photos'), ignore_errors=True)
    shutil.rmtree(os.path.join(DATA, 'xlsx'), ignore_errors=True)
    c.execute("UPDATE meta SET v=? WHERE k='epoch'", (secrets.token_hex(8),))


def api_reset(c, u, body):
    if u['role'] != 'admin' or u.get('real'):
        raise ApiError(403, 'Только администратор')
    if str(body.get('word', '')).strip().upper() != 'СБРОС':
        raise ApiError(400, 'Впишите слово СБРОС')
    c.commit()
    backup(quiet=True)
    wipe(c)
    audit(c, u['login'], 'reset')
    return {'ok': True}


DEMO_READS = ('/api/photo/get', '/api/xls/get', '/api/arch/get', '/api/users', '/api/online', '/api/backup/get', '/api/me', '/api/trainer')


class H(BaseHTTPRequestHandler):
    server_version = 'kassa'
    sys_version = ''

    def log_message(self, fmt, *args):
        pass

    def _send(self, code, obj):
        data = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _read_body(self):
        """Тело запроса: и с Content-Length, и частями (chunked)."""
        if 'chunked' in self.headers.get('Transfer-Encoding', '').lower():
            out = b''
            while True:
                line = self.rfile.readline(100)
                size = int(line.split(b';')[0].strip() or b'0', 16)
                if size == 0:
                    self.rfile.readline(100)
                    break
                out += self.rfile.read(size)
                self.rfile.readline(100)
                if len(out) > MAX_BODY:
                    raise ApiError(413, 'Слишком большой запрос')
            return out
        n = int(self.headers.get('Content-Length', '0') or 0)
        if n > MAX_BODY:
            raise ApiError(413, 'Слишком большой запрос')
        return self.rfile.read(n) if n else b''

    def do_GET(self):
        if self.path == '/api/health':
            return self._send(200, {'ok': True, 'time': now_ms()})
        self._send(404, {'error': 'Нет такого адреса'})

    def do_POST(self):
        try:
            raw = self._read_body()
            body = json.loads(raw) if raw.strip() else {}
            if self.headers.get('X-Demo') and self.path not in DEMO_READS:
                raise ApiError(403, 'Демо-режим: на сервер ничего не записывается')
            with _lock, db() as c:
                if self.path == '/api/login':
                    res = api_login(c, body, self.client_address[0])
                elif self.path == '/api/sync':
                    res = api_sync(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), body)
                elif self.path == '/api/me':
                    res = {'user': user_by_token(c, self.headers.get('Authorization'))}
                elif self.path == '/api/invite/use':
                    res = api_invite_use(c, body, self.client_address[0])
                elif self.path == '/api/invite':
                    res = api_invite(c, user_by_token(c, self.headers.get('Authorization')), body)
                elif self.path in ('/api/arch/put', '/api/arch/get', '/api/arch/del'):
                    if self.path != '/api/arch/get' and self.headers.get('X-As'):
                        raise ApiError(403, 'Режим проверки: только просмотр')
                    res = api_arch(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), self.path, body)
                elif self.path in ('/api/xls/make', '/api/xls/get'):
                    u = user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As'))
                    res = api_xls_make(c, u, body) if self.path == '/api/xls/make' else api_xls_get(c, u, body)
                elif self.path == '/api/online':
                    res = api_online(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')))
                elif self.path == '/api/reset':
                    res = api_reset(c, user_by_token(c, self.headers.get('Authorization')), body)
                elif self.path == '/api/push/reg':
                    res = api_push_reg(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), body)
                elif self.path == '/api/crash':
                    res = api_crash(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), body)
                elif self.path == '/api/trainer':
                    res = api_trainer(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), body)
                elif self.path == '/api/mcp':
                    res = api_mcp(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), body)
                elif self.path == '/api/backup/get':
                    res = api_backup_get(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')))
                elif self.path in ('/api/photo/put', '/api/photo/get', '/api/adduser', '/api/users'):
                    u = user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As'))
                    if u.get('real') and self.path in ('/api/photo/put', '/api/adduser'):
                        raise ApiError(403, 'Режим проверки: только просмотр')
                    if self.path == '/api/photo/put':
                        res = api_photo_put(c, u, body)
                    elif self.path == '/api/photo/get':
                        res = api_photo_get(c, u, body)
                    elif self.path == '/api/adduser':
                        res = api_adduser(c, u, body)
                    else:
                        res = api_users(c, u)
                else:
                    raise ApiError(404, 'Нет такого адреса')
            self._send(200, res)
        except ApiError as e:
            self._send(e.code, {'error': e.msg})
        except (ValueError, json.JSONDecodeError):
            self._send(400, {'error': 'Неверные данные'})
        except Exception as e:  # не роняем сервер
            sys.stderr.write(f'error: {e!r}\n')
            self._send(500, {'error': 'Ошибка сервера'})


def _watch_self():
    """Если файл сервера обновили (выкладка из CI) — выходим, systemd перезапустит."""
    path = os.path.abspath(__file__)
    m = os.path.getmtime(path)
    while True:
        time.sleep(10)
        try:
            if os.path.getmtime(path) != m:
                os._exit(0)
        except OSError:
            pass


class TLSServer(ThreadingHTTPServer):
    daemon_threads = True

    def finish_request(self, request, client_address):
        request.settimeout(30)
        tls = self.ctx.wrap_socket(request, server_side=True)
        super().finish_request(tls, client_address)

    def handle_error(self, request, client_address):
        pass


def serve():
    init()
    srv = TLSServer(('0.0.0.0', PORT), H)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_2
    ctx.load_cert_chain(CERT, KEY)
    srv.ctx = ctx
    threading.Thread(target=_watch_self, daemon=True).start()
    threading.Thread(target=_scheduler, daemon=True).start()
    print(f'kassa api on :{PORT}', flush=True)
    srv.serve_forever()


def adduser(login, name, role, person):
    init()
    if role not in ROLES:
        sys.exit(f'Роль должна быть одной из: {", ".join(ROLES)}')
    with db() as c:
        pin = set_user(c, login.lower(), name, role, person)
        audit(c, 'server', 'adduser', login)
    print(f'ВХОД: логин {login.lower()}  код {pin}')


def users():
    init()
    with db() as c:
        for r in c.execute('SELECT login,name,role,person,active FROM users ORDER BY login'):
            print(' '.join(str(x) for x in r))


def reset():
    """Сброс тестовых данных (с резервной копией). Люди и входы остаются."""
    backup()
    with db() as c:
        wipe(c)
        audit(c, 'server', 'reset')
    print('reset ok')


def backup(quiet=False):
    init()
    d = os.path.join(DATA, 'backup')
    os.makedirs(d, exist_ok=True)
    dst = os.path.join(d, time.strftime('kassa-%Y%m%d-%H%M.db'))
    src = sqlite3.connect(DB)
    out = sqlite3.connect(dst)
    src.backup(out)
    out.close()
    src.close()
    files = sorted(f for f in os.listdir(d) if f.startswith('kassa-'))
    for f in files[:-30]:
        os.remove(os.path.join(d, f))
    if not quiet:
        print('backup ok', dst)


if __name__ == '__main__':
    a = sys.argv[1:]
    if not a or a[0] == 'serve':
        serve()
    elif a[0] == 'adduser' and len(a) == 5:
        adduser(*a[1:])
    elif a[0] == 'users':
        users()
    elif a[0] == 'backup':
        backup()
    elif a[0] == 'reset':
        reset()
    elif a[0] == 'pushtest':
        init()
        with db() as c:
            rows = c.execute('SELECT token, login FROM push').fetchall()
        print('телефонов с уведомлениями:', len(rows), ', '.join(r[1] for r in rows))
        if not os.path.exists(FCM_KEY):
            sys.exit('нет ключа ' + FCM_KEY)
        with open(FCM_KEY) as f:
            print('токен Google:', 'OK' if _fcm_token(json.load(f)) else 'НЕТ')
        if rows and len(a) == 2:
            _push_send([(t, 'Vault', 'Проверка уведомлений', '') for t, lg in rows if lg == a[1]])
            print('отправлено', a[1])
    elif a[0] == 'testmode' and len(a) == 2 and a[1] in ('on', 'off'):
        init()
        with db() as c:
            c.execute("UPDATE meta SET v=? WHERE k='test_mode'", ('1' if a[1] == 'on' else '0',))
        print('testmode', a[1])
    else:
        print(__doc__)
