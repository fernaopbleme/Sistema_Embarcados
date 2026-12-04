// Teste das 4 Edge Functions contra servidores falsos (falso.py). Não usa a nuvem.
// Rodar (da pasta backend/supabase):  deno run -A teste/teste_funcoes.ts
const AQUI = new URL(".", import.meta.url).pathname;
const FUNCOES = AQUI + "../functions/";
const F = "http://127.0.0.1:9999";
const ENV = {
  SUPABASE_URL: F, SUPABASE_SERVICE_ROLE_KEY: "CHAVE", G4_SEGREDO: "s3gr3do",
  NTFY_TOPICO: "g4teste", NTFY_SERVIDOR: F + "/ntfy", EMQX_API: F + "/emqx", EMQX_APP_ID: "a", EMQX_APP_SECRET: "b",
  GEMINI_API_KEY: "chave-gemini", GEMINI_URL: F + "/gemini", FUSO: "America/Sao_Paulo", GEMINI_MODELO: "models/modelo-do-segredo",
};

let erros = 0;
function confere(nome: string, cond: boolean, extra: unknown = "") {
  console.log(`${cond ? "OK  " : "ERRO"}  ${nome}${cond ? "" : "  " + JSON.stringify(extra)}`);
  if (!cond) erros++;
}
const espera = (ms: number) => new Promise((r) => setTimeout(r, ms));
const falso = async (caminho: string, corpo?: unknown) =>
  (await fetch(F + caminho, corpo === undefined ? {} : { method: "POST", body: JSON.stringify(corpo) })).json();
const estado = () => falso("/__estado");

async function sobe(funcao: string) {
  const p = new Deno.Command("deno", {
    args: ["run", "--allow-net", "--allow-env", FUNCOES + funcao + "/index.ts"],
    env: ENV, stdout: "piped", stderr: "piped",
  }).spawn();
  for (let i = 0; i < 100; i++) {
    try { await fetch("http://127.0.0.1:8000", { method: "OPTIONS" }); return p; } catch { await espera(100); }
  }
  throw new Error("função não subiu: " + funcao);
}
async function desce(p: Deno.ChildProcess) {
  p.kill(); await p.status;
  await p.stdout.cancel(); await p.stderr.cancel();
}
const chama = async (corpo: unknown, cab: Record<string, string> = {}) => {
  const r = await fetch("http://127.0.0.1:8000", {
    method: "POST", headers: { "Content-Type": "application/json", ...cab }, body: JSON.stringify(corpo),
  });
  const t = await r.text();
  let j: unknown = t; try { j = JSON.parse(t); } catch { /* texto */ }
  return { status: r.status, corpo: j as Record<string, unknown> };
};

// ---------------------------------------------------------------- 0. o bloco do modelo é igual nas duas funções
const bloco = (f: string) => {
  const s = Deno.readTextFileSync(FUNCOES + f + "/index.ts");
  return s.slice(s.indexOf("// ==== MODELO DE RISCO"), s.indexOf("// ==== FIM DO MODELO DE RISCO"));
};
confere("bloco do modelo idêntico em mqtt-entrada e ia-risco", bloco("mqtt-entrada") === bloco("ia-risco") && bloco("ia-risco").length > 1000);

const servidor = new Deno.Command("python3", { args: [AQUI + "falso.py", "9999"], stdout: "null", stderr: "inherit" }).spawn();
await espera(800);

try {
  // ---------------------------------------------------------------- 1. mqtt-entrada + IA
  await falso("/__reset", {});
  await falso("/__inserir", { tabela: "ia_config", linhas: [{ id: 1, ativa: true, limiar: 0.8, modelo: null }] });
  await falso("/__inserir", { tabela: "estado_atual", linhas: [{ chave: "central", dados: { estado: "ARMADO" } }] });
  let p = await sobe("mqtt-entrada");
  const S = { "x-g4-segredo": "s3gr3do" };
  const ev = (id: string, tipo: string, zona: number | null, ts: string, detalhe = "2 sensores") =>
    chama({ topic: "g4/evento", payload: JSON.stringify({ id, tipo, zona, ts, detalhe, origem: "central" }) }, S);

  // 03:00 em São Paulo = 06:00 UTC: madrugada, 2 sensores -> risco alto -> DISPARAR
  await ev("aaaaaaaa-0000-4000-8000-000000000001", "ZONA_VIOLADA", 2, "2026-12-03T06:00:00+00:00");
  let e = await estado();
  let v = e.db.eventos.find((x: { id: string }) => x.id.endsWith("01"));
  confere("violação de madrugada: IA calculou risco alto", v?.ia_score >= 0.8 && v?.ia_classe === "real", v);
  confere("atributos guardados para o treino", v?.ia_atributos?.madrugada === 1 && v?.ia_atributos?.z2 === 1);
  confere("IA criou comando DISPARAR (origem ia)", e.db.comandos.length === 1 && e.db.comandos[0].cmd === "DISPARAR" && e.db.comandos[0].origem === "ia", e.db.comandos);
  confere("aviso no ntfy cita a IA e o alarme antecipado", /IA: \d+% .*alarme antecipado/.test(e.log.ntfy.at(-1)?.message ?? ""), e.log.ntfy.at(-1));

  // segunda violação 30 s depois: não repete o DISPARAR (1 por minuto)
  await ev("aaaaaaaa-0000-4000-8000-000000000002", "ZONA_VIOLADA", 3, "2026-12-03T06:00:30+00:00");
  e = await estado();
  v = e.db.eventos.find((x: { id: string }) => x.id.endsWith("02"));
  confere("2a zona seguida: atributo zonas_seguidas = 2/4", v?.ia_atributos?.zonas_seguidas === 0.5, v?.ia_atributos);
  confere("não cria 2o DISPARAR no mesmo minuto", e.db.comandos.length === 1);

  // 15:00, 1 sensor só (degradado): risco baixo, não dispara
  await falso("/__reset", {});
  await falso("/__inserir", { tabela: "ia_config", linhas: [{ id: 1, ativa: true, limiar: 0.8, modelo: null }] });
  await falso("/__inserir", { tabela: "estado_atual", linhas: [{ chave: "central", dados: { estado: "ATRASO" } }] });
  await ev("aaaaaaaa-0000-4000-8000-000000000003", "ZONA_VIOLADA", 1, "2026-12-03T18:00:00+00:00", "so 1 sensor (degradado)");
  e = await estado();
  v = e.db.eventos[0];
  confere("violação à tarde com 1 sensor: provável falso, sem DISPARAR", v?.ia_classe === "provavel_falso" && e.db.comandos.length === 0, v);
  confere("aviso no ntfy mostra o risco sem antecipar", /IA: \d+%/.test(e.log.ntfy.at(-1)?.message ?? "") && !/antecipado/.test(e.log.ntfy.at(-1)?.message), e.log.ntfy.at(-1));

  // IA desligada: calcula mas não dispara
  await falso("/__reset", {});
  await falso("/__inserir", { tabela: "ia_config", linhas: [{ id: 1, ativa: false, limiar: 0.8, modelo: null }] });
  await falso("/__inserir", { tabela: "estado_atual", linhas: [{ chave: "central", dados: { estado: "ARMADO" } }] });
  await ev("aaaaaaaa-0000-4000-8000-000000000004", "ZONA_VIOLADA", 2, "2026-12-03T06:00:00+00:00");
  e = await estado();
  confere("IA desligada: calcula o risco mas não dispara", e.db.eventos[0]?.ia_score > 0 && e.db.comandos.length === 0);

  // sem a tabela ia_config (004 não rodou): o evento é salvo e avisado normalmente
  await falso("/__reset", {});
  const r0 = await ev("aaaaaaaa-0000-4000-8000-000000000005", "ZONA_VIOLADA", 2, "2026-12-03T06:00:00+00:00");
  e = await estado();
  confere("sem ia_config: evento salvo e avisado, sem IA", r0.status === 200 && e.db.eventos.length === 1 && e.log.ntfy.length === 1);
  await desce(p);

  // ---------------------------------------------------------------- 2. enviar-comando com zona e origem
  await falso("/__reset", {});
  p = await sobe("enviar-comando");
  const agora = new Date().toISOString();
  const rec = (id: string, extra: Record<string, unknown>) => ({
    type: "INSERT", table: "comandos", schema: "public", old_record: null,
    record: { id, usuario: "u-1", criado_em: agora, enviado_em: null, origem: "app", ...extra },
  });
  await chama(rec("bbbbbbbb-0000-4000-8000-000000000001", { cmd: "ISOLAR", zona: 1, origem: "voz" }), S);
  await chama(rec("bbbbbbbb-0000-4000-8000-000000000002", { cmd: "DISPARAR", usuario: null, origem: "ia" }), S);
  e = await estado();
  const pub = e.log.publish.map((x: { payload: string }) => JSON.parse(x.payload));
  confere("ISOLAR por voz publica zona e origem voz:<usuario>", pub[0]?.cmd === "ISOLAR" && pub[0]?.zona === 1 && pub[0]?.origem === "voz:u-1", pub[0]);
  confere("DISPARAR da IA publica origem ia", pub[1]?.cmd === "DISPARAR" && pub[1]?.origem === "ia" && pub[1]?.zona === undefined, pub[1]);
  await desce(p);

  // ---------------------------------------------------------------- 3. voz-comando
  await falso("/__reset", {});
  p = await sobe("voz-comando");
  const U = { Authorization: "Bearer usuario-bom" };
  let r = await chama({ texto: "desligar a zona 1" });
  confere("voz sem login: 401", r.status === 401);
  r = await chama({ texto: "desligar a zona 1" }, { Authorization: "Bearer chave-anon" });
  confere("voz só com a chave anon: 401", r.status === 401);
  await falso("/__modo", { gemini: { transcricao: "desligar a zona 1", acao: "ISOLAR", zona: 1, confianca: 0.95 } });
  r = await chama({ audio_base64: "A".repeat(2000), mime: "audio/wav" }, U);
  e = await estado();
  const g = e.log.gemini[0];
  confere("começa pelo modelo do segredo GEMINI_MODELO", g?.modelo === "modelo-do-segredo", g?.modelo);
  confere("áudio vai para o Gemini como inline_data com a chave", g?.chave === "chave-gemini" &&
    g?.corpo?.contents?.[0]?.parts?.[1]?.inline_data?.mime_type === "audio/wav", g?.corpo?.contents?.[0]?.parts?.[1]);
  confere("pede JSON com esquema (responseSchema)", !!g?.corpo?.generationConfig?.responseSchema);
  confere("voz: 'desligar a zona 1' -> ISOLAR zona 1", r.status === 200 && r.corpo.acao === "ISOLAR" && r.corpo.zona === 1, r.corpo);
  await falso("/__modo", { gemini: { transcricao: "desliga a zona", acao: "ISOLAR", zona: null, confianca: 0.9 } });
  r = await chama({ texto: "desliga a zona" }, U);
  confere("ISOLAR sem zona vira NENHUMA com motivo", r.corpo.acao === "NENHUMA" && /zona/.test(String(r.corpo.motivo)), r.corpo);
  await falso("/__modo", { gemini: { transcricao: "hã?", acao: "DESARMAR", zona: null, confianca: 0.3 } });
  r = await chama({ texto: "hã" }, U);
  confere("confiança baixa vira NENHUMA", r.corpo.acao === "NENHUMA", r.corpo);
  await falso("/__modo", { gemini: { transcricao: "x", acao: "APAGAR_TUDO", zona: 9, confianca: 1 } });
  r = await chama({ texto: "x" }, U);
  confere("ação fora da lista vira NENHUMA", r.corpo.acao === "NENHUMA" && r.corpo.zona === null, r.corpo);
  // o que aconteceu de verdade: o principal sobrecarregado (503) e o seguinte aposentado (404)
  await falso("/__modo", { gemini_ocupados: ["modelo-do-segredo", "gemini-flash-lite-latest"], gemini_aposentados: ["gemini-3.5-flash-lite"],
    gemini: { transcricao: "foi alarme falso", acao: "DESARMAR", zona: null, confianca: 0.9 } });
  r = await chama({ texto: "foi alarme falso" }, U);
  e = await estado();
  const tentados = e.log.gemini.map((x: { modelo: string }) => x.modelo).slice(-4);
  confere("503 e 404: pula os ocupados e o aposentado, responde pelo próximo", r.status === 200 && r.corpo.acao === "DESARMAR" &&
    tentados.join(",") === "modelo-do-segredo,gemini-flash-lite-latest,gemini-3.5-flash-lite,gemini-3.1-flash-lite", { r: r.corpo, tentados });
  await falso("/__modo", { gemini_ocupados: ["modelo-do-segredo", "gemini-flash-lite-latest", "gemini-3.5-flash-lite", "gemini-3.1-flash-lite",
    "gemini-flash-latest", "gemini-3-flash-preview"] });
  r = await chama({ texto: "foi alarme falso" }, U);
  confere("todos ocupados: 502 com mensagem para tentar de novo", r.status === 502, r);
  await falso("/__modo", { gemini_ocupados: [] });
  r = await chama({ audio_base64: "A".repeat(2000), mime: "video/mp4" }, U);
  confere("formato de áudio estranho: 400", r.status === 400);
  const pre = await fetch("http://127.0.0.1:8000", { method: "OPTIONS" });
  confere("CORS: responde ao OPTIONS do navegador", pre.headers.get("access-control-allow-origin") === "*");
  await pre.text();
  await desce(p);

  // ---------------------------------------------------------------- 4. ia-risco (treino)
  await falso("/__reset", {});
  await falso("/__inserir", { tabela: "ia_config", linhas: [{ id: 1, ativa: true, limiar: 0.8, modelo: null }] });
  // zona 1 às 3h: morador marcou 6 alarmes falsos (gato derrubando coisas); 1 violação desarmada em 30 s
  const linhas = [];
  for (let i = 0; i < 6; i++) {
    linhas.push({ id: `cccccccc-0000-4000-8000-00000000000${i}`, tipo: "ZONA_VIOLADA", zona: 1, detalhe: "2 sensores",
      ts: `2026-11-2${i}T06:00:00+00:00`, rotulo: "falso", ia_atributos: null });
  }
  linhas.push({ id: "cccccccc-0000-4000-8000-000000000010", tipo: "ZONA_VIOLADA", zona: 2, detalhe: "2 sensores",
    ts: "2026-11-30T22:00:00+00:00", rotulo: null, ia_atributos: null });
  linhas.push({ id: "cccccccc-0000-4000-8000-000000000011", tipo: "DESARMADO", zona: null, detalhe: "",
    ts: "2026-11-30T22:00:30+00:00", rotulo: null });
  await falso("/__inserir", { tabela: "eventos", linhas });
  p = await sobe("ia-risco");
  r = await chama({ acao: "treinar" });
  confere("treino sem login: 401", r.status === 401);
  const t0 = performance.now();
  r = await chama({ acao: "treinar" }, U);
  const ms = performance.now() - t0;
  const m = r.corpo?.metricas as Record<string, unknown>;
  confere("treino com login: ok", r.status === 200 && r.corpo.ok === true, r.corpo);
  confere("usou 6 rótulos do morador e 1 rótulo fraco (desarme em 30 s)", m?.rotulados_pelo_morador === 6 && m?.rotulos_fracos === 1, m);
  confere(`treino rápido (${Math.round(ms)} ms, limite de CPU das funções é 2 s)`, ms < 2000);
  e = await estado();
  const cfg = e.db.ia_config[0];
  confere("modelo salvo em ia_config", Array.isArray(cfg?.modelo?.pesos) && cfg.modelo.pesos.length === 11 && !!cfg.treinado_em);
  const iz1 = 4;   // índice do atributo z1
  confere("aprendeu: zona 1 passou a pesar menos (alarmes falsos)", cfg.modelo.pesos[iz1] < -0.3, cfg.modelo.pesos);
  r = await chama({ acao: "treinar" }, { "x-g4-segredo": "s3gr3do" });
  confere("treino por agendamento (x-g4-segredo): ok", r.status === 200);
  await desce(p);

  // o modelo treinado é usado na próxima violação
  await falso("/__inserir", { tabela: "estado_atual", linhas: [{ chave: "central", dados: { estado: "ARMADO" } }] });
  p = await sobe("mqtt-entrada");
  await ev("aaaaaaaa-0000-4000-8000-000000000009", "ZONA_VIOLADA", 1, "2026-12-03T06:00:00+00:00");
  e = await estado();
  v = e.db.eventos.find((x: { id: string }) => x.id.endsWith("09"));
  confere("zona 1 de madrugada agora fica abaixo do limiar (modelo novo)", v?.ia_score < 0.8 && e.db.comandos.length === 0, v?.ia_score);
  await desce(p);
} finally {
  servidor.kill();
  await servidor.status;
}

console.log(`FIM: ${erros} erro(s)`);
Deno.exit(erros ? 1 : 0);
