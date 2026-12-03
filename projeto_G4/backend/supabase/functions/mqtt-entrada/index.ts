// mqtt-entrada — G4
// Edge Function do Supabase que faz o lado "MQTT -> banco" da ponte, sem servidor.
//
// Quem chama: a regra de Data Integration do EMQX Cloud Serverless (ação HTTP Server).
// A cada mensagem nos tópicos do G4 o EMQX faz um POST aqui com {"topic": ..., "payload": ...}.
//
//   g4/esp/status        -> estado_atual 'esp'      (+ aviso quando muda online/offline)
//   g4/central/estado    -> estado_atual 'central'
//   g4/zona/N/estado     -> estado_atual 'zona/N'
//   g4/evento            -> eventos                 (+ aviso no ntfy se for importante)
//                           ZONA_VIOLADA passa pelo modelo de risco (IA): se a chance de invasão
//                           passar do limiar, cria um comando DISPARAR (alarme sem esperar o atraso)
//   g4/cmd/resposta      -> completa a linha em comandos
//
// Mesma lógica de backend/ponte/ponte.py (ao_receber). Use UM dos dois, nunca os dois juntos,
// senão cada aviso chega duas vezes no celular.
//
// Segredos (Supabase > Edge Functions > Secrets):
//   G4_SEGREDO     texto longo aleatório; o EMQX manda no cabeçalho x-g4-segredo
//   NTFY_TOPICO    tópico do ntfy (o mesmo do .env); vazio = sem push
//   NTFY_TOKEN     token de uma conta grátis do ntfy.sh (tk_...). Sem ele o ntfy.sh conta o limite
//                  diário pelo IP, e o IP das Edge Functions é dividido com outros projetos (dá 429)
//   NTFY_SERVIDOR  opcional, padrão https://ntfy.sh
//   MQTT_PREFIXO   opcional, padrão g4
//   FUSO           opcional, padrão America/Sao_Paulo (a hora do dia é atributo do modelo)
// SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY o próprio Supabase já fornece.

const env = (nome: string, padrao = "") => Deno.env.get(nome) ?? padrao;

const P = env("MQTT_PREFIXO", "g4");
const REST = env("SUPABASE_REST_URL") || env("SUPABASE_URL").replace(/\/$/, "") + "/rest/v1";
const CHAVE = env("SUPABASE_SERVICE_ROLE_KEY");
const SEGREDO = env("G4_SEGREDO");
const NTFY_TOPICO = env("NTFY_TOPICO");
const NTFY_SERVIDOR = env("NTFY_SERVIDOR", "https://ntfy.sh").replace(/\/$/, "");
const NTFY_TOKEN = env("NTFY_TOKEN");

const RE_ZONA = new RegExp(`^${P.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}/zona/([1-4])/estado$`);
const RE_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const agora = () => new Date().toISOString().replace(/\.\d{3}Z$/, "Z");

// Mensagem malformada (JSON inválido, campo faltando). Separada dos erros de rede do fetch,
// que também são TypeError no Deno e precisam de 500 para o EMQX tentar de novo.
class Malformada extends Error {}

// ------------------------------------------------------------------ banco (API REST do Supabase)
async function rest(metodo: string, caminho: string, corpo?: unknown, prefer?: string) {
  const r = await fetch(REST + caminho, {
    method: metodo,
    headers: {
      apikey: CHAVE,
      Authorization: `Bearer ${CHAVE}`,
      "Content-Type": "application/json",
      ...(prefer ? { Prefer: prefer } : {}),
    },
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
  });
  const texto = await r.text();
  if (r.status >= 300) {
    console.error(`Supabase ${metodo} ${caminho}: ${r.status} ${texto.slice(0, 200)}`);
    // 400/409/422: o dado veio errado (ex.: ts inválido) e repetir não adianta
    if ([400, 409, 422].includes(r.status)) throw new Malformada("banco recusou o dado");
    throw new Error("falha no banco");
  }
  return texto ? JSON.parse(texto) : null;
}

const salvarEstado = (chave: string, dados: unknown, ts: string) =>
  rest("POST", "/estado_atual?on_conflict=chave",
    { chave, dados, ts, atualizado_em: agora() }, "resolution=merge-duplicates");

async function lerEstado(chave: string) {
  const linhas = await rest("GET", `/estado_atual?select=dados&chave=eq.${encodeURIComponent(chave)}`);
  return linhas?.[0]?.dados ?? null;
}

// Devolve true só se o evento é novo. Com QoS 1 a mesma mensagem pode chegar duas vezes;
// a chave primária ignora a repetida e aí não avisamos de novo.
async function salvarEvento(e: Record<string, unknown>) {
  const linhas = await rest("POST", "/eventos?on_conflict=id", {
    id: e.id, tipo: e.tipo, zona: e.zona ?? null, detalhe: e.detalhe ?? "",
    origem: e.origem ?? "central", ts: e.ts,
  }, "resolution=ignore-duplicates,return=representation");
  return Array.isArray(linhas) && linhas.length > 0;
}

// ------------------------------------------------------------------ avisos (ntfy)
type Aviso = [titulo: string, texto: string, prioridade: number, tags: string[]];

const COMODOS: Record<number, string> = { 1: "noroeste", 2: "nordeste", 3: "sudoeste", 4: "sudeste" };

function textoAviso(e: Record<string, unknown>): Aviso | null {
  const z = e.zona as number | undefined;
  const d = (e.detalhe as string) || "";
  const onde = `Zona ${z} (${COMODOS[z ?? 0] ?? "?"})`;
  switch (e.tipo) {
    case "ZONA_VIOLADA": return [`🚨 ${onde} violada`, d || "sensor disparou", 5, ["rotating_light"]];
    case "ALARME": return ["🔊 ALARME DISPARADO", d || "sirene e contramedidas ligadas", 5, ["loudspeaker"]];
    case "FALHA": return [`⚠️ Falha na ${onde.toLowerCase()}`, d || "verifique o sensor", 4, ["warning"]];
    case "ESP_REINICIADA": return ["⚠️ ESP32 reiniciada", "travou e foi reiniciada pelo FPGA", 3, ["warning"]];
    default: return null;
  }
}

async function avisar([titulo, texto, prioridade, tags]: Aviso) {
  if (!NTFY_TOPICO) return;
  try {
    // publicação em JSON: aceita acentos e emojis no título
    const r = await fetch(NTFY_SERVIDOR + "/", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(NTFY_TOKEN ? { Authorization: `Bearer ${NTFY_TOKEN}` } : {}),
      },
      body: JSON.stringify({ topic: NTFY_TOPICO, title: titulo, message: texto, priority: prioridade, tags }),
    });
    if (r.status !== 200) console.error("ntfy recusou:", (await r.text()).slice(0, 200));
  } catch (erro) {
    console.error("falha ao enviar no ntfy:", erro);
  }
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

// ------------------------------------------------------------------ IA: risco de uma violação
type Risco = { p: number; disparou: boolean };

async function avaliarRisco(e: Record<string, unknown>): Promise<Risco | null> {
  try {
    const cfg = (await rest("GET", "/ia_config?select=ativa,limiar,modelo&id=eq.1"))?.[0];
    if (!cfg) return null;                                   // 004_ia.sql ainda não rodou
    const modelo: Modelo = modeloValido(cfg.modelo) ? cfg.modelo : { atributos: ATRIBUTOS, ...OPINIAO_INICIAL };
    const ts = new Date(e.ts as string);
    const zona = Number(e.zona);
    const iso = (d: Date) => encodeURIComponent(d.toISOString());

    // zonas diferentes violadas nos últimos 2 min (alguém andando pela casa)
    const recentes = await rest("GET",
      `/eventos?select=zona&tipo=eq.ZONA_VIOLADA&ts=gte.${iso(new Date(ts.getTime() - 120_000))}&ts=lte.${iso(ts)}`);
    const zonas = new Set<number>([zona, ...(recentes ?? []).map((r: { zona: number }) => r.zona)]);
    // alarmes falsos que o morador já marcou nessa zona (30 dias)
    const falsos = await rest("GET",
      `/eventos?select=id&tipo=eq.ZONA_VIOLADA&zona=eq.${zona}&rotulo=eq.falso&ts=gte.${iso(new Date(ts.getTime() - 30 * 86_400_000))}&limit=10`);
    const doisSensores = !/degradado|1 sensor/i.test(String(e.detalhe ?? ""));

    const x = atributos(ts, zona, zonas.size, doisSensores, (falsos ?? []).length);
    const p = probabilidade(modelo, x);
    const limiar = Number(cfg.limiar ?? 0.8);
    await rest("PATCH", `/eventos?id=eq.${e.id}`, {
      ia_score: Math.round(p * 1000) / 1000,
      ia_classe: p >= limiar ? "real" : "provavel_falso",
      ia_atributos: Object.fromEntries(ATRIBUTOS.map((n, i) => [n, Math.round(x[i] * 1000) / 1000])),
    });

    // contramedida: só com a central armada, a IA ligada e no máximo 1 DISPARAR por minuto
    const central = (await lerEstado("central"))?.estado;
    let disparou = false;
    if (cfg.ativa && p >= limiar && (central === "ARMADO" || central === "ATRASO")) {
      const ja = await rest("GET",
        `/comandos?select=id&cmd=eq.DISPARAR&criado_em=gte.${iso(new Date(Date.now() - 60_000))}&limit=1`);
      if (!ja?.length) {
        await rest("POST", "/comandos", {
          cmd: "DISPARAR", origem: "ia", detalhe: `risco ${Math.round(p * 100)}% na zona ${zona}`,
        });
        disparou = true;
      }
    }
    console.log(`IA: zona ${zona} risco ${(p * 100).toFixed(0)}% (limiar ${(limiar * 100).toFixed(0)}%, central ${central})` +
      (disparou ? " -> DISPARAR" : ""));
    return { p, disparou };
  } catch (erro) {
    console.error("IA falhou (o evento foi salvo mesmo assim):", erro);   // a IA nunca derruba o alarme
    return null;
  }
}

// ------------------------------------------------------------------ uma mensagem MQTT
function lerJson(bruto: unknown): Record<string, unknown> {
  if (typeof bruto !== "string") return (bruto ?? {}) as Record<string, unknown>;
  try {
    return JSON.parse(bruto);
  } catch {
    throw new Malformada("payload não é JSON");
  }
}

async function tratar(topico: string, bruto: unknown) {
  // o EMQX manda o payload como texto; aceitamos objeto também (teste manual)
  const texto = typeof bruto === "string" ? bruto : JSON.stringify(bruto);

  if (topico === `${P}/esp/status`) {
    const anterior = (await lerEstado("esp"))?.status ?? null;
    await salvarEstado("esp", { status: texto }, agora());
    console.log("ESP", texto);
    if (anterior !== null && anterior !== texto) {
      await avisar(texto === "offline"
        ? ["📡 Central sem internet", "os avisos podem atrasar", 4, ["satellite"]]
        : ["✅ Central conectada de novo", "avisos normalizados", 2, ["white_check_mark"]]);
    }
    return "ok";
  }

  const dados = lerJson(bruto);
  let m: RegExpMatchArray | null;

  if (topico === `${P}/central/estado`) {
    await salvarEstado("central", dados, (dados.ts as string) || agora());
    console.log("central", dados.estado);
  } else if ((m = topico.match(RE_ZONA))) {
    await salvarEstado(`zona/${m[1]}`, dados, (dados.ts as string) || agora());
  } else if (topico === `${P}/evento`) {
    if (!dados.id || !dados.tipo || !dados.ts) throw new Malformada("evento sem id/tipo/ts");
    const novo = await salvarEvento(dados);
    console.log("evento", dados.tipo, dados.zona ? `zona ${dados.zona}` : "", novo ? "" : "(repetido)");
    const risco = novo && dados.tipo === "ZONA_VIOLADA" ? await avaliarRisco(dados) : null;
    const aviso = textoAviso(dados);
    if (aviso && risco) {
      aviso[1] += ` · IA: ${Math.round(risco.p * 100)}% de chance de invasão` +
        (risco.disparou ? ", alarme antecipado" : "");
    }
    if (aviso && novo) await avisar(aviso);
  } else if (topico === `${P}/cmd/resposta`) {
    if (!RE_UUID.test(String(dados.id))) throw new Malformada("resposta sem id válido");
    await rest("PATCH", `/comandos?id=eq.${dados.id}`, {
      ok: Boolean(dados.ok), motivo: dados.motivo || null, respondido_em: agora(),
    });
    console.log("resposta", dados.cmd, dados.ok ? "ok" : dados.motivo);
  } else {
    return "tópico ignorado";
  }
  return "ok";
}

// ------------------------------------------------------------------ HTTP
Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("use POST", { status: 405 });
  if (!SEGREDO || req.headers.get("x-g4-segredo") !== SEGREDO) {
    return new Response("segredo inválido", { status: 401 });
  }
  let corpo: { topic?: string; payload?: unknown };
  try {
    corpo = await req.json();
  } catch {
    return new Response("corpo não é JSON", { status: 400 });
  }
  if (!corpo.topic) return new Response("falta topic", { status: 400 });

  try {
    return new Response(await tratar(corpo.topic, corpo.payload ?? ""), { status: 200 });
  } catch (erro) {
    if (erro instanceof Malformada) {
      // mensagem malformada: responde 200 para o EMQX não ficar repetindo
      console.warn(`mensagem ignorada em ${corpo.topic}:`, erro.message);
      return new Response("mensagem ignorada", { status: 200 });
    }
    console.error(erro);
    return new Response("erro interno", { status: 500 });   // o EMQX tenta de novo
  }
});
