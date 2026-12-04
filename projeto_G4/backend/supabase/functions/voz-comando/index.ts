// voz-comando — G4
// Comando por voz: o app grava a fala e manda para cá; o Gemini transcreve e devolve
// o comando em JSON. A função NÃO executa nada: quem cria o comando (tabela comandos,
// origem "voz") é o app, na hora em que o morador solta o botão (confiança >= 75%)
// ou depois de confirmar (confiança menor).
//
// POST (com o login do morador)
//   {"audio_base64": "...", "mime": "audio/wav"}   ou   {"texto": "desligar a zona 1"}
// -> {"transcricao": "desligar a zona 1", "acao": "ISOLAR", "zona": 1, "confianca": 0.95}
//    acao: ARMAR | DESARMAR | RECONHECER | ISOLAR | REATIVAR | DISPARAR | NENHUMA
//
// Segredos (Supabase > Edge Functions > Secrets):
//   GEMINI_API_KEY   chave grátis do Google AI Studio (aistudio.google.com > Get API key)
//   GEMINI_MODELO    opcional: um modelo ou vários separados por vírgula (tentados nessa ordem)
// Se um modelo estiver sobrecarregado (503), no limite (429), demorar mais de 8 s ou tiver
// sido aposentado (404), tenta o próximo: numa emergência a voz não pode depender de um só.
// Os "flash-lite" vêm primeiro: respondem mais rápido e ficam menos sobrecarregados.
// Publicar com "Enforce JWT verification" DESLIGADO: a função confere o login ela mesma.

const env = (nome: string, padrao = "") => Deno.env.get(nome) ?? padrao;
const BASE = env("SUPABASE_URL").replace(/\/$/, "");
const AUTH = env("SUPABASE_AUTH_URL") || BASE + "/auth/v1";
const CHAVE = env("SUPABASE_SERVICE_ROLE_KEY");
const GEMINI_KEY = env("GEMINI_API_KEY");
const MODELOS = [...new Set([
  ...env("GEMINI_MODELO").split(",").map((m) => m.trim().replace(/^models\//, "")).filter(Boolean),
  "gemini-flash-lite-latest", "gemini-3.5-flash-lite", "gemini-3.1-flash-lite", "gemini-flash-latest",
  "gemini-3-flash-preview",
])];
// erros em que vale tentar outro modelo (404 = modelo aposentado ou não liberado para a conta)
const PASSAGEIRO = [404, 429, 500, 503, 504];
const GEMINI_URL = env("GEMINI_URL", "https://generativelanguage.googleapis.com/v1beta/models");

const ACOES = ["ARMAR", "DESARMAR", "RECONHECER", "ISOLAR", "REATIVAR", "DISPARAR", "NENHUMA"] as const;
const MIMES = ["audio/wav", "audio/x-wav", "audio/mp3", "audio/mpeg", "audio/aac", "audio/ogg", "audio/flac", "audio/webm"];
const MAX_AUDIO = 1_500_000;   // ~1,1 MB de áudio (cerca de 30 s em WAV 16 kHz)

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const resposta = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), { status, headers: { ...CORS, "Content-Type": "application/json" } });

const INSTRUCOES = `Você é o assistente de voz de um alarme residencial com 4 zonas (cômodos):
zona 1 = noroeste (PIR e vibração), zona 2 = nordeste (microfone e porta com reed),
zona 3 = sudoeste (toque e barreira laser), zona 4 = sudeste (tapete de pressão e ultrassom).
Transcreva a fala (português do Brasil) e escolha UMA ação:
- ARMAR: ligar/ativar o alarme da casa inteira.
- DESARMAR: desligar/desativar o alarme da casa inteira, "cheguei", "pode desligar o alarme",
  "foi alarme falso", "fui eu", "foi engano", "cancela o alarme", "para de tocar".
- RECONHECER: reconhecer ou limpar as falhas.
- ISOLAR: desligar, ignorar ou isolar UMA zona (precisa da zona). Ex.: "desligar zona 1", "ignora o quarto nordeste".
- REATIVAR: ligar, reativar ou voltar a vigiar UMA zona (precisa da zona).
- DISPARAR: pânico, socorro, "dispara o alarme", "tem alguém aqui".
- NENHUMA: não é um comando do alarme, ou faltou a zona, ou não deu para entender.
Atenção: "desligar a zona N" é ISOLAR; "desligar o alarme" é DESARMAR.
Na dúvida entre duas ações, use NENHUMA. confianca vai de 0 a 1.`;

const ESQUEMA = {
  type: "OBJECT",
  properties: {
    transcricao: { type: "STRING" },
    acao: { type: "STRING", enum: [...ACOES] },
    zona: { type: "INTEGER", nullable: true },
    confianca: { type: "NUMBER" },
  },
  required: ["transcricao", "acao", "confianca"],
};

async function usuarioLogado(req: Request): Promise<boolean> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return false;
  const r = await fetch(AUTH + "/user", { headers: { apikey: CHAVE, Authorization: auth } });
  if (r.status !== 200) return false;
  const u = await r.json();
  return typeof u?.id === "string" && u.id.length > 0;
}

type Interpretacao = { transcricao: string; acao: string; zona: number | null; confianca: number };

async function chamarModelo(modelo: string, partes: unknown[]): Promise<Response> {
  return await fetch(`${GEMINI_URL}/${modelo}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_KEY },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: INSTRUCOES }] },
      contents: [{ role: "user", parts: partes }],
      generationConfig: { temperature: 0, responseMimeType: "application/json", responseSchema: ESQUEMA },
    }),
    signal: AbortSignal.timeout(8_000),
  });
}

async function interpretar(partes: unknown[]): Promise<Interpretacao> {
  let ultimo = "";
  for (const modelo of MODELOS) {
    let r: Response;
    try {
      r = await chamarModelo(modelo, partes);
    } catch (erro) {                                   // tempo esgotado ou rede
      ultimo = `${modelo}: ${erro}`;
      console.warn("Gemini sem resposta, tentando outro modelo:", ultimo);
      continue;
    }
    const texto = await r.text();
    if (PASSAGEIRO.includes(r.status)) {
      ultimo = `${modelo}: ${r.status}`;
      console.warn(`Gemini ${modelo} indisponível (${r.status}), tentando outro modelo`);
      continue;
    }
    if (r.status !== 200) throw new Error(`Gemini ${modelo} ${r.status}: ${texto.slice(0, 300)}`);
    const json = JSON.parse(texto);
    const saida = json?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
    if (modelo !== MODELOS[0]) console.log(`respondido pelo modelo de reserva ${modelo}`);
    return JSON.parse(saida);
  }
  throw new Error(`todos os modelos do Gemini ocupados (${ultimo})`);
}

// Garante que só sai um comando que a central conhece, com zona quando precisa.
function validar(i: Partial<Interpretacao>): Interpretacao & { motivo?: string } {
  const transcricao = String(i.transcricao ?? "").slice(0, 300);
  let acao = ACOES.includes(i.acao as typeof ACOES[number]) ? String(i.acao) : "NENHUMA";
  const zona = Number.isInteger(i.zona) && (i.zona as number) >= 1 && (i.zona as number) <= 4 ? i.zona as number : null;
  const confianca = Math.max(0, Math.min(1, Number(i.confianca) || 0));
  let motivo: string | undefined;
  if ((acao === "ISOLAR" || acao === "REATIVAR") && zona === null) {
    acao = "NENHUMA"; motivo = "diga qual zona (1 a 4)";
  }
  if (acao !== "NENHUMA" && confianca < 0.5) {
    acao = "NENHUMA"; motivo = "não entendi bem, fale de novo";
  }
  return { transcricao, acao, zona: acao === "ISOLAR" || acao === "REATIVAR" ? zona : null, confianca, motivo };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return resposta({ erro: "use POST" }, 405);
  if (!(await usuarioLogado(req))) return resposta({ erro: "faça login" }, 401);
  if (!GEMINI_KEY) return resposta({ erro: "falta o segredo GEMINI_API_KEY" }, 500);

  let corpo: { audio_base64?: string; mime?: string; texto?: string };
  try {
    corpo = await req.json();
  } catch {
    return resposta({ erro: "corpo não é JSON" }, 400);
  }

  let partes: unknown[];
  if (typeof corpo.texto === "string" && corpo.texto.trim()) {
    partes = [{ text: `Frase digitada pelo morador: "${corpo.texto.trim().slice(0, 300)}"` }];
  } else if (typeof corpo.audio_base64 === "string" && corpo.audio_base64.length > 100) {
    const mime = (corpo.mime ?? "audio/wav").toLowerCase();
    if (!MIMES.includes(mime)) return resposta({ erro: `formato de áudio não aceito: ${mime}` }, 400);
    if (corpo.audio_base64.length > MAX_AUDIO * 4 / 3) return resposta({ erro: "áudio longo demais" }, 413);
    partes = [{ text: "Áudio do morador:" }, { inline_data: { mime_type: mime, data: corpo.audio_base64 } }];
  } else {
    return resposta({ erro: "mande audio_base64 ou texto" }, 400);
  }

  try {
    const r = validar(await interpretar(partes));
    console.log(`voz: "${r.transcricao}" -> ${r.acao}${r.zona ? " zona " + r.zona : ""} (${r.confianca})`);
    return resposta(r);
  } catch (erro) {
    console.error(erro);
    return resposta({ erro: "não consegui interpretar agora, tente de novo" }, 502);
  }
});
