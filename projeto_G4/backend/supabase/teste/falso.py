"""Servidores falsos para testar as Edge Functions sem nuvem (backend/supabase/teste).
PostgREST (subconjunto: eq, gte, lte, in, order, limit, on_conflict, Prefer), Auth (/auth/v1/user),
API do EMQX (/emqx/publish), ntfy (/ntfy/) e Gemini (/gemini/<modelo>:generateContent).
Estado em memória; /__estado mostra tudo, /__reset limpa, /__modo muda respostas."""
import json, re, sys, uuid
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qsl, unquote

DB = {"estado_atual": [], "eventos": [], "comandos": [], "ia_config": []}
CHAVE = {"estado_atual": "chave", "eventos": "id", "comandos": "id", "ia_config": "id"}
LOG = {"ntfy": [], "publish": [], "gemini": []}
MODO = {"emqx": 200, "gemini": None, "gemini_ocupados": [], "gemini_aposentados": []}   # 503 / 404


def ts(v):
    try:
        return datetime.fromisoformat(str(v).replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def casa(linha, campo, cond):
    v = linha.get(campo)
    op, _, alvo = cond.partition(".")
    alvo = unquote(alvo)
    if op == "eq":
        return str(v).lower() == alvo.lower() if isinstance(v, bool) else str(v) == alvo
    if op in ("gte", "lte"):
        a, b = ts(v), ts(alvo)
        if a is None or b is None:
            return False
        return a >= b if op == "gte" else a <= b
    if op == "in":
        return str(v) in alvo.strip("()").split(",")
    if op == "is":
        return v is None if alvo == "null" else True
    return True


def filtrar(tabela, consulta):
    linhas = list(DB[tabela])
    ordem, limite = None, None
    for k, v in consulta:
        if k in ("select", "on_conflict"):
            continue
        if k == "order":
            ordem = v
        elif k == "limit":
            limite = int(v)
        else:
            linhas = [l for l in linhas if casa(l, k, v)]
    if ordem:
        campo, _, sentido = ordem.partition(".")
        linhas.sort(key=lambda l: ts(l.get(campo)) or 0, reverse=sentido == "desc")
    return linhas[:limite] if limite else linhas


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _corpo(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"null")

    def _r(self, cod, obj=None):
        b = b"" if obj is None else json.dumps(obj).encode()
        self.send_response(cod)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def _tabela(self):
        u = urlparse(self.path)
        return u.path.rsplit("/", 1)[-1], parse_qsl(u.query, keep_blank_values=True)

    def do_GET(self):
        u = urlparse(self.path)
        if u.path == "/__estado":
            return self._r(200, {"db": DB, "log": LOG})
        if u.path == "/auth/v1/user":
            if self.headers.get("Authorization") == "Bearer usuario-bom":
                return self._r(200, {"id": "11111111-1111-4111-8111-111111111111"})
            return self._r(401, {"msg": "invalid JWT"})
        t, q = self._tabela()
        self._r(200, filtrar(t, q))

    def do_POST(self):
        u = urlparse(self.path)
        c = self._corpo()
        if u.path == "/__reset":
            for k in DB: DB[k].clear()
            for k in LOG: LOG[k].clear()
            MODO.update({"emqx": 200, "gemini": None, "gemini_ocupados": [], "gemini_aposentados": []})
            return self._r(200, {})
        if u.path == "/__modo":
            MODO.update(c); return self._r(200, {})
        if u.path == "/__inserir":
            DB[c["tabela"]].extend(c["linhas"]); return self._r(200, {})
        if u.path == "/ntfy/":
            LOG["ntfy"].append(c); return self._r(200, {})
        if u.path == "/emqx/publish":
            LOG["publish"].append(c)
            if MODO["emqx"] == 202:
                return self._r(202, {"message": "no_matching_subscribers", "reason_code": 16})
            return self._r(MODO["emqx"], {"id": "X"})
        if u.path.startswith("/gemini/"):
            modelo = u.path.split("/")[2].split(":")[0]
            LOG["gemini"].append({"modelo": modelo, "chave": self.headers.get("x-goog-api-key"), "corpo": c})
            if modelo in MODO["gemini_aposentados"]:
                return self._r(404, {"error": {"code": 404, "message": "no longer available to new users", "status": "NOT_FOUND"}})
            if modelo in MODO["gemini_ocupados"]:
                return self._r(503, {"error": {"code": 503, "message": "high demand", "status": "UNAVAILABLE"}})
            texto = json.dumps(MODO["gemini"] or {"transcricao": "?", "acao": "NENHUMA", "confianca": 0.2})
            return self._r(200, {"candidates": [{"content": {"parts": [{"text": texto}]}}]})
        assert self.headers["apikey"] == "CHAVE", "apikey errada"
        t, q = self._tabela()
        linha = dict(c)
        if t == "comandos":
            linha.setdefault("id", str(uuid.uuid4()))
            linha.setdefault("criado_em", datetime.now(timezone.utc).isoformat())
        if t == "eventos" and ts(linha.get("ts")) is None:
            return self._r(400, {"message": "invalid input syntax for type timestamp"})
        k = CHAVE[t]
        ja = [l for l in DB[t] if l.get(k) == linha.get(k)]
        prefer = self.headers.get("Prefer", "")
        if ja and "ignore-duplicates" in prefer:
            return self._r(201, [])
        if ja and "merge-duplicates" in prefer:
            ja[0].update(linha)
        else:
            DB[t].append(linha)
        self._r(201, [linha] if "return=representation" in prefer else None)

    def do_PATCH(self):
        t, q = self._tabela()
        c = self._corpo()
        for l in filtrar(t, q):
            l.update(c)
        self._r(204)


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 9999), H).serve_forever()
