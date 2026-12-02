"""
ntfy.py — G4
2º canal de aviso: notificação push no celular pelo ntfy (https://ntfy.sh), sem conta e sem telefone.

Cada morador instala o app ntfy (Android/iPhone) e assina o tópico do .env (NTFY_TOPICO).
O nome do tópico funciona como senha: quem souber o nome recebe os avisos. Por isso ele é longo,
aleatório e fica só no .env, fora do GitHub.
"""
import logging
import threading

import httpx

log = logging.getLogger("ntfy")


class Ntfy:
    def __init__(self, topico, servidor="https://ntfy.sh", token=None):
        self.topico = topico
        self.servidor = servidor.rstrip("/")
        cab = {"Authorization": f"Bearer {token}"} if token else {}
        self.http = httpx.Client(timeout=10, headers=cab)

    def _enviar(self, titulo, texto, prioridade, tags):
        # publicação em JSON: aceita acentos e emojis no título (cabeçalhos HTTP não aceitam)
        try:
            r = self.http.post(self.servidor + "/", json={
                "topic": self.topico, "title": titulo, "message": texto,
                "priority": prioridade, "tags": tags})
            if r.status_code != 200:
                log.error("ntfy recusou a mensagem: %s", r.text[:200])
        except httpx.HTTPError as erro:
            log.error("falha ao enviar no ntfy: %s", erro)

    def avisar(self, titulo, texto, prioridade=3, tags=None):
        """Envia em segundo plano para não atrasar a ponte."""
        threading.Thread(target=self._enviar, args=(titulo, texto, prioridade, tags or []),
                         daemon=True).start()
