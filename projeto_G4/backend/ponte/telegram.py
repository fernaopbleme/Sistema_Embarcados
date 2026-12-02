"""
telegram.py — G4
Bot do Telegram: 2º canal de aviso ("Zona 3 violada") e consulta rápida (/status).

Usa "long polling" (getUpdates): o próprio backend pergunta ao Telegram se há mensagens novas.
Não precisa de endereço público nem de webhook, então funciona igual no Mac e na Azure.
"""
import logging
import re
import threading
import time

import httpx

log = logging.getLogger("telegram")
CODIGO_VALIDO = re.compile(r"^[A-Za-z0-9]{16,64}$")


class Bot:
    def __init__(self, token, banco, api="https://api.telegram.org"):
        self.base = f"{api}/bot{token}"
        self.banco = banco
        self.http = httpx.Client(timeout=45)
        self.offset = 0

    # ---------------------------------------------------------- envio
    def enviar(self, chat_id, texto):
        try:
            r = self.http.post(f"{self.base}/sendMessage", json={"chat_id": chat_id, "text": texto})
            if r.status_code != 200:
                log.error("Telegram recusou a mensagem: %s", r.text[:200])
        except httpx.HTTPError as erro:
            log.error("falha ao enviar no Telegram: %s", erro)

    def avisar_todos(self, texto):
        """Manda para todos os moradores que ligaram o Telegram (em segundo plano)."""
        def tarefa():
            for perfil in self.banco.perfis_com_telegram():
                self.enviar(perfil["telegram_chat_id"], texto)
        threading.Thread(target=tarefa, daemon=True).start()

    # ---------------------------------------------------------- mensagens recebidas
    def _tratar(self, msg):
        chat = msg["chat"]["id"]
        texto = (msg.get("text") or "").strip()

        if texto.startswith("/start"):
            partes = texto.split(maxsplit=1)
            codigo = partes[1].strip() if len(partes) > 1 else ""
            if not CODIGO_VALIDO.match(codigo):
                self.enviar(chat, "Para receber os avisos, abra o app do Alarme G4 e toque em "
                                  "\"Avisos no Telegram\".")
                return
            perfil = self.banco.vincular_telegram(codigo, chat)
            if perfil:
                log.info("Telegram ligado para %s", perfil.get("nome"))
                self.enviar(chat, f"Pronto, {perfil.get('nome')}! Você vai receber aqui os avisos "
                                  "do Alarme G4. Mande /status para ver como está a casa.")
            else:
                self.enviar(chat, "Link inválido ou já usado. Gere um novo no app.")
        elif texto == "/status":
            if not self.banco.chat_vinculado(chat):
                self.enviar(chat, "Este chat não está ligado a nenhum morador. Use o botão "
                                  "\"Avisos no Telegram\" no app.")
                return
            self.enviar(chat, self.banco.resumo_estado())
        else:
            self.enviar(chat, "Comandos: /status (estado da casa).")

    def _rodar(self):
        while True:
            try:
                r = self.http.get(f"{self.base}/getUpdates",
                                  params={"timeout": 30, "offset": self.offset})
                dados = r.json()
                if not dados.get("ok"):
                    log.error("getUpdates: %s", str(dados)[:200])
                    time.sleep(5)
                    continue
                for u in dados.get("result", []):
                    self.offset = u["update_id"] + 1
                    if "message" in u:
                        self._tratar(u["message"])
            except (httpx.HTTPError, ValueError, KeyError) as erro:
                log.error("falha ao ler o Telegram: %s", erro)
                time.sleep(5)

    def iniciar(self):
        threading.Thread(target=self._rodar, daemon=True).start()
        log.info("bot do Telegram rodando")
