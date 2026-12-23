#!/usr/bin/env python3
"""Сервер учёта Vault. Только стандартная библиотека Python 3.

Хранит документы (операции, люди, пересчёты) в SQLite. Каждое изменение
получает номер seq; телефон забирает всё, что новее его последнего номера.

Запуск сервиса:   python3 kassa_api.py serve
Новый вход:       python3 kassa_api.py adduser ЛОГИН "Имя" РОЛЬ ID_ЧЕЛОВЕКА
Список входов:    python3 kassa_api.py users
Резервная копия:  python3 kassa_api.py backup
Сброс тестовых:   python3 kassa_api.py reset
Режим проверки:   python3 kassa_api.py testmode on|off
"""
import base64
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
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOME = os.path.expanduser('~')
DATA = os.environ.get('KASSA_DATA', os.path.join(HOME, 'kassa-data'))
DB = os.path.join(DATA, 'kassa.db')
CERT = os.path.join(DATA, 'tls', 'cert.pem')
KEY = os.path.join(DATA, 'tls', 'key.pem')
PORT = int(os.environ.get('KASSA_PORT', '8443'))
KINDS = ('op', 'person', 'recount', 'ticket', 'report', 'cfg')
ROLES = ('treasurer', 'ceo', 'admin', 'employee')
MAX_BODY = 4_000_000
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
        CREATE TABLE IF NOT EXISTS audit(
          at INTEGER NOT NULL, login TEXT NOT NULL, action TEXT NOT NULL, detail TEXT NOT NULL);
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
        # Режим проверки: администратор действует глазами другого человека (только в тестовый период).
        if c.execute("SELECT v FROM meta WHERE k='test_mode'").fetchone()[0] != '1':
            raise ApiError(403, 'Режим проверки выключен')
        p = get_doc(c, 'person', as_)
        if not p:
            raise ApiError(400, 'Нет такого человека')
        r = c.execute('SELECT role FROM users WHERE person=?', (as_,)).fetchone()
        role = r[0] if r else (p.get('rights') if p.get('rights') in ROLES else 'employee')
        u = {'login': f"{row[0]}>{as_}", 'name': p.get('n', as_), 'role': role, 'person': as_, 'real': 'admin'}
    return u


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


def allow(c, u, kind, did, b):
    """Что этот пользователь может записать. Возвращает тело для записи или None."""
    role, me = u['role'], u['person']
    old = get_doc(c, kind, did)
    if role == 'treasurer' and kind in ('op', 'recount'):
        return b
    if kind == 'op':
        if b.get('who') != me or (old and old.get('who') != me):
            return None
        if old and old.get('st') in DONE:
            return None  # подтверждённое меняет только финансовый менеджер
        b['st'] = 'pend'
        b['by'] = (old or {}).get('by', me)
        return b
    if kind == 'person':
        if role == 'admin':
            if b.get('rights') in ROLES:
                c.execute('UPDATE users SET role=? WHERE person=?', (b['rights'], did))
            if old:
                b['lim'] = old.get('lim')  # лимиты ставит только CEO
            else:
                b['st'] = 'wait'  # нового человека утверждает CEO
                b.pop('lim', None)
            return b
        if not old:
            return None  # новых людей добавляет только администратор
        nb = dict(old)
        if role == 'ceo':
            if b.get('st') in ('on', 'off', 'rejected'):
                nb['st'] = b['st']
            nb['lim'] = b.get('lim')
            return nb
        if role == 'treasurer':
            if old.get('st') in ('on', 'off') and b.get('st') in ('on', 'off'):
                nb['st'] = b['st']
            return nb
        return None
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
    if kind == 'cfg':
        return b if role in ('treasurer', 'admin') and did == 'main' else None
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
    if role in ('treasurer', 'ceo', 'admin'):
        return True
    if kind == 'person':
        return True
    if kind in ('op', 'ticket'):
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
    for d in docs:
        kind, did, b = d.get('kind'), d.get('id'), d.get('body')
        if kind not in KINDS or not isinstance(did, str) or not did or not isinstance(b, dict):
            continue
        nb = allow(c, u, kind, did, b)
        if nb is None:
            rejected.append({'kind': kind, 'id': did})
            continue
        if nb != b or get_doc(c, kind, did) != nb:
            put_doc(c, u, kind, did, nb)
        accepted += 1
    if accepted or rejected:
        audit(c, u['login'], 'sync', f'{accepted} приняты, {len(rejected)} отклонены')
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
    return {'seq': seq, 'epoch': epoch, 'accepted': accepted, 'rejected': rejected, 'user': u, 'docs': out}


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
    return bool(o) and o.get('who') == u['person']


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


def api_users(c, u):
    if u['role'] not in ('admin', 'ceo'):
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


def wipe(c):
    """Сброс тестовых данных: операции, пересчёты, отчёты, обращения, фото. Люди и входы остаются."""
    c.execute("DELETE FROM docs WHERE kind!='person'")
    import shutil
    shutil.rmtree(os.path.join(DATA, 'photos'), ignore_errors=True)
    c.execute("UPDATE meta SET v=? WHERE k='epoch'", (secrets.token_hex(8),))


def api_reset(c, u):
    if u['role'] != 'admin' or u.get('real'):
        raise ApiError(403, 'Только администратор')
    if c.execute("SELECT v FROM meta WHERE k='test_mode'").fetchone()[0] != '1':
        raise ApiError(403, 'Тестовый период закончен: сброс выключен')
    c.commit()
    backup(quiet=True)
    wipe(c)
    audit(c, u['login'], 'reset')
    return {'ok': True}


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
            with _lock, db() as c:
                if self.path == '/api/login':
                    res = api_login(c, body, self.client_address[0])
                elif self.path == '/api/sync':
                    res = api_sync(c, user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As')), body)
                elif self.path == '/api/me':
                    res = {'user': user_by_token(c, self.headers.get('Authorization'))}
                elif self.path == '/api/reset':
                    res = api_reset(c, user_by_token(c, self.headers.get('Authorization')))
                elif self.path in ('/api/photo/put', '/api/photo/get', '/api/adduser', '/api/users'):
                    u = user_by_token(c, self.headers.get('Authorization'), self.headers.get('X-As'))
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
    elif a[0] == 'testmode' and len(a) == 2 and a[1] in ('on', 'off'):
        init()
        with db() as c:
            c.execute("UPDATE meta SET v=? WHERE k='test_mode'", ('1' if a[1] == 'on' else '0',))
        print('testmode', a[1])
    else:
        print(__doc__)
