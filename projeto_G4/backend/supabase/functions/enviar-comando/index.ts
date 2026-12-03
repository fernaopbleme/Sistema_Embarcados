// enviar-comando — G4
// Edge Function do Supabase que faz o lado "banco -> MQTT" da ponte, sem servidor.
//
// Quem chama: um Database Webhook do Supabase (INSERT na tabela comandos).
// O app grava a linha; o webhook manda {"type":"INSERT","record":{...}} para cá;
// a função publica {"cmd","id","origem"[,"zona"]} em g4/cmd pela API REST do EMQX
// e marca enviado_em. A resposta da central volta por g4/cmd/resposta -> mqtt-entrada.
//
// Mesma lógica de enviar_comandos() em backend/ponte/ponte.py, com uma melhora:
// se ninguém está assinando g4/cmd (ESP32 offline), o comando já volta como recusado.
//
// Segredos (Supabase > Edge Functions > Secrets):
//   G4_SEGREDO        o mesmo da mqtt-entrada; o webhook manda no cabeçalho x-g4-segredo
//   EMQX_API          endereço da API do deployment, ex.: https://xxxx.ala.us-east-1.emqxsl.com:8443/api/v5
//   EMQX_APP_ID       App ID da API key do deployment
//   EMQX_APP_SECRET   App Secret da API key
//   MQTT_PREFIXO      opcional, padrão g4

const env = (nome: string, padrao = "") => Deno.env.get(nome) ?? padrao;

const P = env("MQTT_PREFIXO", "g4");
const REST = env("SUPABASE_REST_URL") || env("SUPABASE_URL").replace(/\/$/, "") + "/rest/v1";
const CHAVE = env("SUPABASE_SERVICE_ROLE_KEY");
const SEGREDO = env("G4_SEGREDO");
const EMQX_API = env("EMQX_API").replace(/\/$/, "");
const EMQX_AUTH = "Basic " + btoa(`${env("EMQX_APP_ID")}:${env("EMQX_APP_SECRET")}`);
const VALIDADE_S = 60;   // comando mais velho que isso é descartado (não arma a casa horas depois)

const agora = () => new Date().toISOString().replace(/\.\d{3}Z$/, "Z");

async function atualizarComando(id: string, campos: Record<string, unknown>) {
  const r = await fetch(`${REST}/comandos?id=eq.${id}`, {
    method: "PATCH",
    headers: { apikey: CHAVE, Authorization: `Bearer ${CHAVE}`, "Content-Type": "application/json" },
    body: JSON.stringify(campos),
  });
  if (r.status >= 300) throw new Error(`Supabase PATCH comandos: ${r.status} ${(await r.text()).slice(0, 200)}`);
}

const recusar = (id: string, motivo: string) =>
  atualizarComando(id, { enviado_em: agora(), ok: false, motivo, respondido_em: agora() });

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("use POST", { status: 405 });
  if (!SEGREDO || req.headers.get("x-g4-segredo") !== SEGREDO) {
    return new Response("segredo inválido", { status: 401 });
  }

  let cmd: { id: string; cmd: string; usuario: string | null; criado_em: string; enviado_em: string | null;
             zona?: number | null; origem?: string };
  try {
    const corpo = await req.json();
    if (corpo.type !== "INSERT" || corpo.table !== "comandos") return new Response("ignorado", { status: 200 });
    cmd = corpo.record;
    if (!cmd?.id || !cmd.cmd) throw new Error();
  } catch {
    return new Response("corpo inválido", { status: 400 });
  }
  if (cmd.enviado_em) return new Response("já enviado", { status: 200 });

  try {
    const idade_s = (Date.now() - Date.parse(cmd.criado_em)) / 1000;
    if (idade_s > VALIDADE_S) {
      await recusar(cmd.id, "expirado (backend estava fora do ar)");
      console.warn("comando", cmd.cmd, "expirado");
      return new Response("expirado", { status: 200 });
    }

    // origem no evento da central: "app:<usuario>", "voz:<usuario>" ou "ia"
    const origem = cmd.origem === "ia" ? "ia" : `${cmd.origem === "voz" ? "voz" : "app"}:${cmd.usuario}`;
    const pedido: Record<string, unknown> = { cmd: cmd.cmd, id: cmd.id, origem };
    if (cmd.zona) pedido.zona = cmd.zona;
    const r = await fetch(`${EMQX_API}/publish`, {
      method: "POST",
      headers: { Authorization: EMQX_AUTH, "Content-Type": "application/json" },
      body: JSON.stringify({ topic: `${P}/cmd`, qos: 1, payload: JSON.stringify(pedido) }),
    });
    const resposta = await r.text();

    if (r.status === 200) {
      await atualizarComando(cmd.id, { enviado_em: agora() });
      console.log("comando", cmd.cmd, "enviado");
      return new Response("enviado", { status: 200 });
    }
    if (r.status === 202 && resposta.includes("no_matching_subscribers")) {
      // ninguém assinando g4/cmd: a ESP32 está sem internet
      await recusar(cmd.id, "central sem conexão");
      console.warn("comando", cmd.cmd, "recusado: central sem conexão");
      return new Response("central offline", { status: 200 });
    }
    console.error("EMQX recusou a publicação:", r.status, resposta.slice(0, 200));
    await recusar(cmd.id, "falha ao publicar no broker");
    return new Response("falha no broker", { status: 502 });
  } catch (erro) {
    console.error(erro);
    return new Response("erro interno", { status: 500 });
  }
});
