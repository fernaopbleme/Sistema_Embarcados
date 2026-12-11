// ia-risco — G4
// Treina o modelo de risco (regressão logística) e grava os pesos em ia_config.
// A inferência acontece em mqtt-entrada, a cada ZONA_VIOLADA.
//
// Quem chama:
//   * o app (botão "Treinar a IA" no Histórico), com o login do morador; ou
//   * um agendamento (pg_cron), com o cabeçalho x-g4-segredo.
// POST {"acao": "treinar"} -> {"ok": true, "metricas": {...}, "modelo": {...}}
//
// Exemplos de treino:
//   1. 600 exemplos iniciais gerados a partir da opinião do grupo (OPINIAO_INICIAL),
//      para o modelo já funcionar no primeiro dia;
//   2. violações que o morador marcou no Histórico ("invasão" ou "alarme falso"): peso 5;
//   3. violações seguidas de desarme em até 90 s, sem alarme: provável morador chegando
//      em casa, contam como "falso" com peso 1,5 (rótulo fraco).
//
// Segredos: G4_SEGREDO (o mesmo das outras funções). FUSO opcional.
// Publicar com "Enforce JWT verification" DESLIGADO: a função confere o login ela mesma.

const env = (nome: string, padrao = "") => Deno.env.get(nome) ?? padrao;
const BASE = env("SUPABASE_URL").replace(/\/$/, "");
const REST = env("SUPABASE_REST_URL") || BASE + "/rest/v1";
const AUTH = env("SUPABASE_AUTH_URL") || BASE + "/auth/v1";
const CHAVE = env("SUPABASE_SERVICE_ROLE_KEY");
const SEGREDO = env("G4_SEGREDO");

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-g4-segredo",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const resposta = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), { status, headers: { ...CORS, "Content-Type": "application/json" } });

async function rest(metodo: string, caminho: string, corpo?: unknown) {
  const r = await fetch(REST + caminho, {
    method: metodo,
    headers: { apikey: CHAVE, Authorization: `Bearer ${CHAVE}`, "Content-Type": "application/json" },
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
  });
  const texto = await r.text();
  if (r.status >= 300) throw new Error(`Supabase ${metodo} ${caminho}: ${r.status} ${texto.slice(0, 200)}`);
  return texto ? JSON.parse(texto) : null;
}

// true se o Authorization é de um usuário logado (a chave anon sozinha não basta)
async function usuarioLogado(req: Request): Promise<boolean> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return false;
  const r = await fetch(AUTH + "/user", { headers: { apikey: CHAVE, Authorization: auth } });
  if (r.status !== 200) return false;
  const u = await r.json();
  return typeof u?.id === "string" && u.id.length > 0;
}

// ==== MODELO DE RISCO (bloco igual em mqtt-entrada e ia-risco; o teste confere) ====
// Regressão logística: p(invasão) = sigmoide(b + w · x).
// Atributos (x) de uma violação de zona, todos entre -1 e 1:
const ATRIBUTOS = [
  "hora_sin", "hora_cos",   // hora do dia no fuso da casa, em círculo (23h fica perto de 0h)
  "madrugada",              // 1 entre 0h e 6h
  "fim_de_semana",          // 1 no sábado e no domingo
  "z1", "z2", "z3", "z4",   // qual zona
  "zonas_seguidas",         // zonas diferentes violadas nos últimos 2 min (0 a 1)
  "dois_sensores",          // 1 = os 2 sensores da zona confirmaram; 0 = só 1 (degradado)
  "falsos_na_zona",         // alarmes falsos marcados nessa zona nos últimos 30 dias (0 a 1)
] as const;
type Vetor = number[];
type Modelo = { atributos: readonly string[]; pesos: number[]; vies: number };

const FUSO = Deno.env.get("FUSO") ?? "America/Sao_Paulo";

function horaLocal(ts: Date): { hora: number; diaSemana: number } {
  const p = Object.fromEntries(new Intl.DateTimeFormat("en-US", {
    timeZone: FUSO, hour: "numeric", minute: "numeric", weekday: "short", hourCycle: "h23",
  }).formatToParts(ts).map((x) => [x.type, x.value]));
  const dias: Record<string, number> = { Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6 };
  return { hora: Number(p.hour) + Number(p.minute) / 60, diaSemana: dias[p.weekday] ?? 1 };
}

function atributos(ts: Date, zona: number, zonasSeguidas: number, doisSensores: boolean, falsosNaZona: number): Vetor {
  const { hora, diaSemana } = horaLocal(ts);
  const ang = (2 * Math.PI * hora) / 24;
  return [
    Math.sin(ang), Math.cos(ang),
    hora < 6 ? 1 : 0,
    diaSemana === 0 || diaSemana === 6 ? 1 : 0,
    zona === 1 ? 1 : 0, zona === 2 ? 1 : 0, zona === 3 ? 1 : 0, zona === 4 ? 1 : 0,
    Math.min(Math.max(zonasSeguidas, 1), 4) / 4,
    doisSensores ? 1 : 0,
    Math.min(falsosNaZona, 5) / 5,
  ];
}

const sigmoide = (z: number) => 1 / (1 + Math.exp(-z));

function probabilidade(m: Modelo, x: Vetor): number {
  let z = m.vies;
  for (let i = 0; i < x.length; i++) z += (m.pesos[i] ?? 0) * x[i];
  return sigmoide(z);
}

// Conhecimento inicial (antes de haver rótulos): quanto cada atributo pesa na chance de
// invasão, na opinião do grupo. Vira um conjunto de exemplos sintéticos para o treino.
const OPINIAO_INICIAL = { vies: -1.6, pesos: [0.2, 1.3, 1.2, 0.4, -0.1, 0.4, 0.1, 0.2, 2.6, 1.1, -2.2] };

function geradorAleatorio(semente: number) {   // mulberry32: mesmo resultado a cada treino
  return () => {
    semente |= 0; semente = (semente + 0x6D2B79F5) | 0;
    let t = Math.imul(semente ^ (semente >>> 15), 1 | semente);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

type Exemplo = { x: Vetor; y: number; peso: number };

function exemplosIniciais(n = 600): Exemplo[] {
  const rnd = geradorAleatorio(4);
  const base = new Date("2026-01-05T00:00:00Z").getTime();
  const lista: Exemplo[] = [];
  for (let i = 0; i < n; i++) {
    const ts = new Date(base + Math.floor(rnd() * 14 * 24 * 3600) * 1000);
    const zona = 1 + Math.floor(rnd() * 4);
    const seguidas = rnd() < 0.75 ? 1 : 2 + Math.floor(rnd() * 3);
    const x = atributos(ts, zona, seguidas, rnd() < 0.7, rnd() < 0.8 ? 0 : 1 + Math.floor(rnd() * 5));
    const p = probabilidade({ atributos: ATRIBUTOS, ...OPINIAO_INICIAL }, x);
    lista.push({ x, y: rnd() < p ? 1 : 0, peso: 1 });
  }
  return lista;
}

// Descida do gradiente com regularização L2. Exemplos reais pesam mais que os iniciais.
function treinar(exemplos: Exemplo[], epocas = 400, taxa = 0.5, l2 = 0.001): Modelo {
  const d = ATRIBUTOS.length;
  const w = new Array(d).fill(0);
  let b = 0;
  const somaPesos = exemplos.reduce((s, e) => s + e.peso, 0) || 1;
  for (let ep = 0; ep < epocas; ep++) {
    const gw = new Array(d).fill(0);
    let gb = 0;
    for (const e of exemplos) {
      let z = b;
      for (let i = 0; i < d; i++) z += w[i] * e.x[i];
      const erro = (sigmoide(z) - e.y) * e.peso;
      for (let i = 0; i < d; i++) gw[i] += erro * e.x[i];
      gb += erro;
    }
    for (let i = 0; i < d; i++) w[i] -= taxa * (gw[i] / somaPesos + l2 * w[i]);
    b -= taxa * (gb / somaPesos);
  }
  return { atributos: ATRIBUTOS, pesos: w.map((v) => Math.round(v * 1e4) / 1e4), vies: Math.round(b * 1e4) / 1e4 };
}

function modeloValido(m: unknown): m is Modelo {
  const x = m as Modelo;
  return !!x && Array.isArray(x.pesos) && x.pesos.length === ATRIBUTOS.length && typeof x.vies === "number";
}
// ==== FIM DO MODELO DE RISCO ====

// ------------------------------------------------------------------ treino
type Violacao = { id: string; ts: string; zona: number; detalhe: string; rotulo: string | null;
                  ia_atributos: Record<string, number> | null };
type Marco = { tipo: string; ts: string };

function rotulosEExemplos(violacoes: Violacao[], marcos: Marco[]) {
  const reais: Exemplo[] = [];
  let rotulados = 0, fracos = 0;
  const t = (s: string) => new Date(s).getTime();
  for (const v of violacoes) {
    let y: number | null = null, peso = 0;
    if (v.rotulo === "invasao" || v.rotulo === "falso") {
      y = v.rotulo === "invasao" ? 1 : 0; peso = 5; rotulados++;
    } else {
      // desarme em até 90 s depois da violação, antes de qualquer alarme: morador chegando
      const tv = t(v.ts);
      const depois = marcos.filter((m) => t(m.ts) > tv && t(m.ts) <= tv + 90_000)
        .sort((a, b) => t(a.ts) - t(b.ts));
      if (depois.length && depois[0].tipo === "DESARMADO") { y = 0; peso = 1.5; fracos++; }
    }
    if (y === null) continue;
    let x: Vetor;
    if (v.ia_atributos && ATRIBUTOS.every((n) => typeof v.ia_atributos![n] === "number")) {
      x = ATRIBUTOS.map((n) => v.ia_atributos![n]);
    } else {
      const tv = t(v.ts);
      const seguidas = new Set(violacoes.filter((o) => t(o.ts) <= tv && t(o.ts) >= tv - 120_000).map((o) => o.zona)).size;
      const falsos = violacoes.filter((o) => o.zona === v.zona && o.rotulo === "falso" &&
        t(o.ts) < tv && t(o.ts) >= tv - 30 * 86_400_000).length;
      x = atributos(new Date(v.ts), v.zona, seguidas, !/degradado|1 sensor/i.test(v.detalhe), falsos);
    }
    reais.push({ x, y, peso });
  }
  return { reais, rotulados, fracos };
}

async function treinarETalvezSalvar() {
  const desde = encodeURIComponent(new Date(Date.now() - 180 * 86_400_000).toISOString());
  const violacoes: Violacao[] = await rest("GET",
    `/eventos?select=id,ts,zona,detalhe,rotulo,ia_atributos&tipo=eq.ZONA_VIOLADA&ts=gte.${desde}&order=ts.asc&limit=5000`);
  const marcos: Marco[] = await rest("GET",
    `/eventos?select=tipo,ts&tipo=in.(DESARMADO,ALARME)&ts=gte.${desde}&order=ts.asc&limit=5000`);

  const { reais, rotulados, fracos } = rotulosEExemplos(violacoes, marcos);
  const iniciais = exemplosIniciais();
  const modelo = treinar([...iniciais, ...reais], 300);

  const cfg = (await rest("GET", "/ia_config?select=limiar&id=eq.1"))?.[0];
  const limiar = Number(cfg?.limiar ?? 0.8);
  const acertos = reais.filter((e) => (probabilidade(modelo, e.x) >= 0.5 ? 1 : 0) === e.y).length;
  const metricas = {
    exemplos_iniciais: iniciais.length,
    rotulados_pelo_morador: rotulados,
    rotulos_fracos: fracos,
    acuracia_nos_reais: reais.length ? Math.round((acertos / reais.length) * 1000) / 1000 : null,
    limiar,
    // atributos que mais aumentam e mais diminuem a chance de invasão (para explicar na banca)
    mais_pesam: ATRIBUTOS.map((n, i) => ({ atributo: n, peso: modelo.pesos[i] }))
      .sort((a, b) => Math.abs(b.peso) - Math.abs(a.peso)).slice(0, 5),
  };
  await rest("PATCH", "/ia_config?id=eq.1", { modelo, metricas, treinado_em: new Date().toISOString() });
  return { modelo, metricas };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return resposta({ erro: "use POST" }, 405);
  const porSegredo = !!SEGREDO && req.headers.get("x-g4-segredo") === SEGREDO;
  if (!porSegredo && !(await usuarioLogado(req))) return resposta({ erro: "faça login" }, 401);
  let acao = "treinar";
  try { acao = (await req.json())?.acao ?? "treinar"; } catch { /* corpo vazio: treinar */ }
  if (acao !== "treinar") return resposta({ erro: "ação desconhecida" }, 400);
  try {
    const r = await treinarETalvezSalvar();
    console.log("modelo treinado", JSON.stringify(r.metricas));
    return resposta({ ok: true, ...r });
  } catch (erro) {
    console.error(erro);
    return resposta({ erro: "falha no treino" }, 500);
  }
});
