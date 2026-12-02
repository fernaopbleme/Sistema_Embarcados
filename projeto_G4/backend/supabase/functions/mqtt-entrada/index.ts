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
    const aviso = textoAviso(dados);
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
