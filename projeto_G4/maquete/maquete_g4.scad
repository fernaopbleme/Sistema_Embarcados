// =====================================================================
//  Maquete modular - Projeto Final Sistemas Embarcados (Mackenzie) - G4
//  Casa 2x2 comodos (Z1..Z4) + hub central de cabos + casa de maquinas
//  Unidade: mm.  Impressora alvo: Creality K1C (220 x 220 x 250)
//
//  Gerar uma peca pela linha de comando:
//    openscad -D 'part="piso"' -D 'zona=1' -o piso_Z1.stl maquete_g4.scad
//  ou troque "part" abaixo e use F6 + Export STL no OpenSCAD.
//
//  Pecas: piso, parede_interna, parede_externa_porta, parede_externa_janela,
//         porta, chave, pe, hub, tampa_hub, base_eletronica, base_agua,
//         bandeja_basys, suporte_pir, capuz_pir, suporte_ultrassom,
//         suporte_laser, suporte_ldr, suporte_modulo, suporte_estrobo,
//         tapete_fsr_base, tapete_fsr_tampa, teste_encaixe, berco_esp32, montagem
//  Visualizacao: vis_sensores (cada sensor no seu suporte), vis_porta
// =====================================================================

part = "montagem";
zona = 1;            // 1..4 (so muda a etiqueta do piso)
$fn  = 40;

// ---------------- grade e encaixes ----------------
GRID  = 200;              // passo da grade (cada comodo = 20 x 20 cm)
GAP   = 0.6;              // folga entre modulos vizinhos
T     = GRID - GAP;       // lado real do piso (199.4)
MD    = 140 - GAP;        // profundidade da casa de maquinas (139.4)
N     = 36;               // recorte do canto de cada piso para o hub
DK    = 5;                // espessura do piso
FOOT  = 12;               // altura dos pes (passagem de cabos por baixo)
HW    = 100;              // altura das paredes
WT    = 2.4;              // espessura das paredes
SLOT  = WT + 0.4;         // largura do trilho/ranhura
P     = 10;               // pilar de canto (10 x 10)
PD    = 3;                // profundidade da ranhura dentro do pilar
E     = P/2;              // linha de centro da parede a partir da borda
RAIL_H= 3;  RAIL_W = 1.6;
CL    = 0.3;              // folga nas pontas da parede
L_EXT = T - 2*P + 2*PD - 2*CL;       // parede externa  (184.8)
L_INT = T - N - 2*P + 2*PD - 2*CL;   // parede interna  (148.8)
HUB   = 2*N + GAP - 2*CL;            // lado do hub     (72.0)

// chave borboleta (encaixe entre modulos, entra por cima)
// CHAVE = false: modulos so encostados lado a lado, sem recorte nas bordas (escolha do grupo,
// 04/12: os recortes deixavam a maquete feia). true volta os encaixes.
CHAVE = false;
KN = 5; KW = 8; KD = 10; KC = 0.15;
SOCK_L = [T/2 - 40, T/2 + 40];       // posicoes nas bordas de 199.4
SOCK_S = [MD/2 - 30, MD/2 + 30];     // posicoes nas bordas de 139.4

// porta
DW = 46; DH = 72; SILL = 10; DTOP = SILL + DH;  FW = 6; FR = 6.4;
DDW = DW - 1; DDH = DH - 1; DT = 4.4;
// reed MC-38 (caixinha 27,3 x 13,5 x 9 mm, fita dupla-face): sensor no batente, ima na porta
MC_L = 27.3; MC_W = 13.5; MC_H = 9;
MC_Y_DOOR = 25;                      // centro do ima na porta (coordenada da porta)
MC_Y_WALL = SILL + 0.5 + MC_Y_DOOR;  // mesmo centro, na parede
TTP = [16.2, 11.6];                  // modulo TTP223
PIN_D = 1.95;                        // pino = pedaco de filamento 1,75

// keystone RJ45 (confira com a peca de teste)
KS_W = 14.9; KS_H = 16.4; KS_PANEL = 1.8;
KS_Z = FOOT + DK + 22;

// Basys 3 (4,8 x 2,8 pol = 121,9 x 71,1 mm) - meca a sua placa
BL = 122; BW = 71.2;

ZLBL = ["PIR+VIBRACAO", "MIC+REED", "CAPACIT+BARREIRA", "FORCA+ULTRASSOM"];

// =====================================================================
//  utilitarios 2D
// =====================================================================
module room2d() difference() { square([T, T]); translate([-1, -1]) square([N + 1, N + 1]); }

module socket2d()
    polygon([[-1, -(KN + KC - 0.3)], [KD + KC, -(KW + KC)], [KD + KC, KW + KC], [-1, KN + KC - 0.3]]);

module key2d()
    polygon([[-(KD + GAP/2), -KW], [-GAP/2, -KN], [GAP/2, -KN], [KD + GAP/2, -KW],
             [KD + GAP/2, KW], [GAP/2, KN], [-GAP/2, KN], [-(KD + GAP/2), KW]]);

module place_sockets(W, H, sx, sy) if (CHAVE) {
    for (s = sx) { translate([s, 0]) rotate(90) children(); translate([s, H]) rotate(-90) children(); }
    for (s = sy) { translate([0, s]) children(); translate([W, s]) rotate(180) children(); }
}

function far(p, list, d) = min([for (c = list) norm(p - c)]) > d;

// =====================================================================
//  PISO DO COMODO
// =====================================================================
CABLE_R = [[52, 52], [T/2, 42], [42, T/2], [T/2, T - 42], [T - 42, T/2], [T - 45, T - 45]];
GRID_R  = [for (x = [30:20:170]) for (y = [30:20:170])
              if (!(x < N + P + 14 && y < N + P + 14) && far([x, y], CABLE_R, 11)) [x, y]];
// pes longe dos encaixes da chave (x ou y entre 51,6 e 67,9 / 131,6 e 147,9 nas bordas)
FEET_R  = [[78, 16], [T/2, 16], [T - 16, 16], [16, 78], [16, T/2], [16, T - 16],
           [T/2, T - 16], [T - 16, T - 16], [T - 16, T/2], [T/2, T/2]];
POSTS_R = [[T - P, T - P], [T - P, 0], [0, T - P], [N, 0], [0, N]];
// linhas de centro das paredes, sentido com o lado externo a esquerda
W_TOP   = [[P, T - E], [T - P, T - E]];
W_RIGHT = [[T - E, T - P], [T - E, P]];
W_BOT   = [[T - P, E], [N + P, E]];
W_LEFT  = [[E, N + P], [E, T - P]];
WALLS_R = [W_TOP, W_RIGHT, W_BOT, W_LEFT];

module along(w, off, width, h, ext = 0) {   // caixa ao longo de uma parede
    a = w[0]; b = w[1];
    if (a[1] == b[1]) translate([min(a[0], b[0]) - ext, a[1] + off, 0]) cube([abs(b[0] - a[0]) + 2*ext, width, h]);
    else              translate([a[0] + off, min(a[1], b[1]) - ext, 0]) cube([width, abs(b[1] - a[1]) + 2*ext, h]);
}

module room_deck2d() difference() {
    room2d();
    place_sockets(T, T, SOCK_L, SOCK_L) socket2d();
    for (c = CABLE_R) translate(c) circle(d = 14);
    for (g = GRID_R) translate(g) circle(d = 3.3);
}

module piso_body(z) union() {
    linear_extrude(DK) room_deck2d();
    difference() {                      // trilhos da parede, abertos em cima de cada encaixe da chave
        for (w = WALLS_R) {
            along(w,  SLOT/2,          RAIL_W, DK + RAIL_H);
            along(w, -SLOT/2 - RAIL_W, RAIL_W, DK + RAIL_H);
        }
        translate([0, 0, DK - 0.5]) linear_extrude(RAIL_H + 2)
            place_sockets(T, T, SOCK_L, SOCK_L) offset(delta = 1) socket2d();
    }
    difference() {
        for (p = POSTS_R) translate([p[0], p[1], 0]) cube([P, P, DK + HW]);
        for (w = WALLS_R) translate([0, 0, DK]) along(w, -SLOT/2, SLOT, HW + 1, PD);
    }
    translate([N + P + 10, 13, DK - 0.01]) linear_extrude(0.8)
        text(str("Z", z, "  ", ZLBL[z - 1]), size = 6, font = "Liberation Sans:style=Bold");
}

module piso() difference() {
    piso_body(zona);
    for (f = FEET_R) translate([f[0], f[1], -0.01]) cylinder(d = 8.2, h = 3);
}

// =====================================================================
//  PAREDES  (modeladas deitadas: x = comprimento, y = altura,
//            z = espessura; z = 0 e a face externa)
// =====================================================================
module parede(L, tipo = "lisa") {
    xd0 = L/2 - DW/2; xd1 = L/2 + DW/2;
    difference() {
        union() {
            cube([L, HW, WT]);
            if (tipo == "porta") {
                translate([xd0 - FW, 4, 0])    cube([DW + 2*FW, SILL - 4, FR]);       // soleira
                translate([xd0 - FW, DTOP, 0]) cube([DW + 2*FW, FW, FR]);             // verga
                translate([xd0 - FW, 4, 0])    cube([FW, DTOP - 4, FR]);              // batente da dobradica
                translate([xd0 - FW, DTOP, 0]) cube([FW + 8, HW - DTOP, FR]);         // reforco do pino ate o topo
                translate([xd1, 4, 0])         cube([FW, DTOP + FW - 4, FR]);         // batente do trinco
                translate([xd1, MC_Y_WALL - 16, 0]) cube([18, 32, FR]);              // apoio do reed MC-38
                translate([0, 0, FR - 0.01]) difference() {                          // berco: 3 lados, aberto embaixo p/ o fio
                    translate([xd1 + 0.4, MC_Y_WALL - MC_L/2 - 0.3, 0]) cube([MC_W + 3.0, MC_L + 1.8, 2]);
                    translate([xd1 + 1.6, MC_Y_WALL - MC_L/2 - 2, -1]) cube([MC_W + 0.6, MC_L + 2.6, 4]);
                }
            }
        }
        if (tipo == "porta") {
            translate([xd0, SILL, -1]) cube([DW, DH, FR + 2]);                        // vao
            translate([xd0 + 3, 5, DT/2]) rotate([-90, 0, 0]) cylinder(d = PIN_D, h = HW);   // pino
        }
        if (tipo == "janela") translate([L/2 - 25, 45, -1]) cube([50, 40, WT + 2]);
    }
}

// porta: z = 0 face externa (macaneta), z = DT face interna
module porta_inst() difference() {
    union() {
        hull() {
            translate([2.5, 0, DT/2]) rotate([-90, 0, 0]) cylinder(r = DT/2, h = DDH);
            translate([DDW - 0.01, 0, 0]) cube([0.01, DDH, DT]);
        }
        translate([33, 52, 0]) mirror([0, 0, 1]) cylinder(d = 14, h = 2);                // placa de toque (TTP223 atras)
    }
    translate([2.5, -1, DT/2]) rotate([-90, 0, 0]) cylinder(d = 2.1, h = DDH + 2);      // pino
    translate([DDW - 0.2 - MC_W - 0.6, MC_Y_DOOR - MC_L/2 - 0.3, DT - 0.6]) cube([MC_W + 0.6, MC_L + 0.6, 2]);  // marca do ima MC-38
    translate([33 - TTP[0]/2, 52 - TTP[1]/2, 1.0]) cube([TTP[0], TTP[1], DT]);          // TTP223
    translate([22, 15, -1]) cylinder(d = 3.2, h = DT + 2);                              // SW-420
}
module porta() translate([0, 0, DT]) mirror([0, 0, 1]) porta_inst();   // face interna na mesa

// =====================================================================
//  PECAS PEQUENAS
// =====================================================================
module chave() linear_extrude(DK - 0.3) key2d();
module pe() { cylinder(d = 18, h = FOOT); translate([0, 0, FOOT - 0.01]) cylinder(d = 7.9, h = 2.8); }

// =====================================================================
//  HUB CENTRAL DE CABOS (4 keystones RJ45, um por zona)
// =====================================================================
HUB_H = FOOT + DK + HW;
KS_ROT = [90, 0, 180, -90];      // Z1 (NO), Z2 (NE), Z3 (SO), Z4 (SE)

module ks_label(t) translate([0, HUB/2 - 0.01, KS_Z + 14]) rotate([90, 0, 180])
    linear_extrude(0.8) text(t, size = 7, halign = "center", valign = "center", font = "Liberation Sans:style=Bold");

module hub() {
    difference() {
        translate([-HUB/2, -HUB/2, 0]) cube([HUB, HUB, HUB_H]);
        translate([-HUB/2 + WT, -HUB/2 + WT, -1]) cube([HUB - 2*WT, HUB - 2*WT, HUB_H + 2]);
        for (a = [0:90:270]) rotate(a) translate([-25, HUB/2 - WT - 1, -1]) cube([50, WT + 2, FOOT + 1]);
        for (i = [0:3]) rotate(KS_ROT[i]) translate([18, 0, 0]) {
            translate([-KS_W/2, HUB/2 - WT - 1, KS_Z - KS_H/2]) cube([KS_W, WT + 2, KS_H]);
            translate([-11, HUB/2 - WT - 1, KS_Z - 13]) cube([22, 1 + WT - KS_PANEL, 26]);
        }
    }
    for (i = [0:3]) rotate(KS_ROT[i]) translate([18, 0, 0]) ks_label(str("Z", i + 1));
}

module tampa_hub() difference() {
    union() {
        translate([-HUB/2, -HUB/2, 0]) cube([HUB, HUB, 2]);
        difference() {
            translate([-HUB/2 + WT + 0.3, -HUB/2 + WT + 0.3, -5]) cube([HUB - 2*WT - 0.6, HUB - 2*WT - 0.6, 5]);
            translate([-HUB/2 + WT + 1.9, -HUB/2 + WT + 1.9, -6]) cube([HUB - 2*WT - 3.8, HUB - 2*WT - 3.8, 7]);
        }
    }
    translate([0, 0, 1.4]) linear_extrude(1) text("HUB", size = 12, halign = "center", valign = "center",
                                                   font = "Liberation Sans:style=Bold");
}

// =====================================================================
//  CASA DE MAQUINAS (2 modulos 20 x 14 cm)
// =====================================================================
CABLE_M = [[T/2, 42], [T/2 + 60, 42]];
GRID_M  = [for (x = [20:20:180]) for (y = [20:20:120]) if (far([x, y], CABLE_M, 15)) [x, y]];
FEET_M  = [[16, 16], [T/2, 16], [T - 16, 16], [16, MD - 16], [T/2, MD - 16], [T - 16, MD - 16], [T/2, MD/2]];

module base_eletronica(lbl = "ELETRONICA: BASYS 3 + ESP32 + BORNES") difference() {
    union() {
        linear_extrude(DK) difference() {
            square([T, MD]);
            place_sockets(T, MD, SOCK_L, SOCK_S) socket2d();
            for (c = CABLE_M) translate(c) circle(d = 22);
            for (g = GRID_M) translate(g) circle(d = 3.3);
        }
        translate([20, 10.5, DK - 0.01]) linear_extrude(0.8)
            text(lbl, size = 5, font = "Liberation Sans:style=Bold");
    }
    for (f = FEET_M) translate([f[0], f[1], -0.01]) cylinder(d = 8.2, h = 3);
}

module base_potencia() base_eletronica("POTENCIA 12 V: FONTE, 555 ESTROBO, RELE CERCA");

module base_agua() difference() {
    union() {
        linear_extrude(DK) difference() { square([T, MD]); place_sockets(T, MD, SOCK_L, SOCK_S) socket2d(); }
        difference() {                                                       // bandeja de contencao
            translate([14, 14, 0]) cube([T - 28, MD - 28, DK + 12]);
            translate([16, 16, DK]) cube([T - 32, MD - 32, 20]);
            translate([T/2 - 8, MD - 17, DK + 5]) cube([16, 4, 20]);         // passagem de fios
        }
        translate([24, 24, DK - 0.01]) linear_extrude(0.8)
            text("AGUA / NEVOA - LONGE DA ELETRONICA", size = 5, font = "Liberation Sans:style=Bold");
    }
    for (f = FEET_M) translate([f[0], f[1], -0.01]) cylinder(d = 8.2, h = 3);
}

module bandeja_basys() {
    TL = BL + 16; TW = BW + 16;
    difference() {
        translate([-TL/2, -TW/2, 0]) cube([TL, TW, 3]);
        translate([-45, -22, -1]) cube([90, 44, 5]);
        for (sx = [-1, 1], sy = [-1, 1]) translate([sx*40, sy*40, -1]) cylinder(d = 3.4, h = 5);
    }
    for (sx = [-1, 1], sy = [-1, 1]) scale([sx, sy, 1]) translate([BL/2 + 0.5, BW/2 + 0.5, 0]) {
        translate([-12, -12, 0]) cube([12, 12, 8]);                 // apoio (placa a 8 mm)
        translate([0, -6, 0]) cube([2, 8, 12]);                     // batente lateral
        translate([-6, 0, 0]) cube([8, 2, 12]);                     // batente frontal
    }
}

// =====================================================================
//  SUPORTES DOS SENSORES (encaixam por cima de qualquer parede)
//  coordenadas de uso: topo da parede em z = 0, face interna em y = 0,
//  comodo em y > 0.  Exportados ja deitados para imprimir sem suporte.
// =====================================================================
module clip(w, depth) translate([-w/2, 0, 0]) {
    translate([0, -5.0, 0])   cube([w, 8.2, 2.4]);          // ponte sobre a parede
    translate([0, -5.0, -15]) cube([w, 2.4, 15]);           // aba externa
    translate([0, 0.2, -depth]) cube([w, 3, depth]);        // placa interna
}

module print_side(w) translate([0, 0, w/2]) rotate([0, 90, 0]) children();   // imprime de lado

// PIR HC-SR501: placa 32x24, furos M2 a 28 mm, lente 23 mm (espacadores de 16 mm p/ os conectores)
module suporte_pir_inst() difference() {
    union() {
        clip(40, 40);
        for (sx = [-14, 14]) translate([sx, 3.1, -20]) rotate([-90, 0, 0]) cylinder(d = 6, h = 16);
    }
    for (sx = [-14, 14]) translate([sx, 4, -20]) rotate([-90, 0, 0]) cylinder(d = 1.8, h = 18);
}
module capuz_pir() difference() {          // capuz: encaixa por atrito sobre a lente
    cylinder(d = 26.6, h = 24);
    translate([0, 0, -1]) cylinder(d = 23.6, h = 26);
}

// HC-SR04: placa 45x20 desliza por cima entre dois trilhos.
// v2: canal fundo (a placa medida tem 3 mm com as soldas e CIs de tras) e o trilho so toca
// 1 mm da borda por tras, para nao travar nos CIs perto das bordas. Atras da placa fica tudo livre.
HC_W    = 45;     // largura da placa
HC_T    = 3.0;    // espessura TOTAL: placa + soldas/CIs de tras (medida no paquimetro)
HC_FOLGA= 0.6;    // folga do canal
HC_AR   = 2.0;    // vao extra entre a parede do suporte e o fundo do canal
HC_TRAS = 1.0;    // quanto o batente de tras entra na borda da placa
HC_FRENTE = 0.8;  // quanto a aba da frente entra na borda (os "olhos" ficam a ~1 mm da borda)
module suporte_ultrassom_inst() {
    xb = HC_W/2 + 0.4;               // face interna do trilho (folga lateral 0,4)
    yb = 3.2 + HC_AR;                // fundo do canal
    yf = yb + HC_T + HC_FOLGA;       // frente do canal
    difference() {
        union() {
            clip(56, 40);
            for (s = [-1, 1]) scale([s, 1, 1]) {
                translate([xb, 3.1, -34]) cube([3.0, yf + 1.5 - 3.1, 26]);                 // trilho
                translate([HC_W/2 - HC_TRAS, 3.1, -34]) cube([xb - HC_W/2 + HC_TRAS + 0.01, yb - 3.1, 26]);       // batente de tras
                translate([HC_W/2 - HC_FRENTE, yf, -34]) cube([xb - HC_W/2 + HC_FRENTE + 0.01, 1.5, 26]);       // aba da frente
            }
            translate([-xb - 3, 3.1, -36]) cube([2*xb + 6, yf + 1.5 - 3.1, 3.8]);         // prateleira
        }
        translate([-8, 2.9, -37]) cube([16, yf - 2.9 + 1, 6]);                             // passagem dos pinos e do conector
    }
}
HC_Y = 3.2 + HC_AR + HC_FOLGA/2;     // onde a placa fica (para as previas)

// Barreira optica: laser KY-008 + modulo LDR, feixe paralelo a parede por dentro da porta
BEAM_Y = 17; BEAM_Z = -65;           // feixe a 17 mm da parede e 35 mm acima do piso
KY_L = 18.2; KY_W = 15; KY_D = 6;    // placa do KY-008 e diametro da cabeca do laser
KY_H = 3.5;                          // altura do centro do laser acima da placa
LDR_L = 31.3; LDR_W = 14.7;          // placa do modulo LDR
LDR_UP = 8;                          // LDR elevado da placa
LDR_HOLE = 6.5;                      // centro do furo M3 ate a borda dos pinos (aprox.)

// laser deitado numa prateleira, apontando para +x; amarrar com abracadeira
module suporte_laser_inst() {
    zs = BEAM_Z - KY_H - 1.6;        // fundo da placa
    difference() {
        union() {
            translate([-2, 0, 0]) clip(30, -zs + 4);
            translate([-15, 3.1, zs - 3]) cube([26, 27 - 3.1, 4]);                          // prateleira
            translate([9, 3.1, zs - 3]) cube([3, 27 - 3.1, 21]);                             // guia do feixe
        }
        translate([-14, BEAM_Y - KY_W/2 - 0.3, zs]) cube([KY_L + 0.6, KY_W + 0.6, 3]);       // encaixe da placa
        translate([8, BEAM_Y, BEAM_Z]) rotate([0, 90, 0]) cylinder(d = KY_D + 0.8, h = 6);   // furo do laser
        for (yy = [BEAM_Y - KY_W/2 - 2.4, BEAM_Y + KY_W/2 + 0.6]) translate([-6, yy, zs - 4]) cube([4, 1.8, 6]);  // abracadeira
    }
}

// modulo LDR em pe, de frente para o laser (-x), pinos para cima, preso por M3
module suporte_ldr_inst() {
    zb = BEAM_Z - 2.5;               // borda de baixo da placa (LDR ~2,5 mm acima dela)
    zt = zb + LDR_L;                 // borda de cima (lado dos pinos)
    difference() {
        union() {
            translate([-12, 0, 0]) clip(36, -zb + 4);
            translate([0, 3.1, zb - 2]) cube([3, 27 - 3.1, LDR_L + 2]);                       // aleta onde a placa encosta
            translate([-3, BEAM_Y - LDR_W/2, zb - 2]) cube([3.01, LDR_W, 2]);                 // apoio da borda de baixo
            translate([-28, BEAM_Y, BEAM_Z]) rotate([0, 90, 0]) cylinder(d = 12, h = 16);    // tubo contra luz ambiente
            translate([-28, 3.1, BEAM_Z - 6]) cube([16, BEAM_Y - 3.1, 4]);                     // apoio do tubo
        }
        translate([-29, BEAM_Y, BEAM_Z]) rotate([0, 90, 0]) cylinder(d = 8, h = 18);
        hull() for (dz = [-2.5, 2.5]) translate([-1, BEAM_Y, zt - LDR_HOLE + dz]) rotate([0, 90, 0]) cylinder(d = 3.4, h = 6);  // rasgo do M3
    }
}
module print_up(h) translate([0, 0, 2.4]) rotate([180, 0, 0]) children();   // imprime com a ponte na mesa

// Modulo generico (KY-038, SW-420, comparador LM393): furo M3 em ressalto
module suporte_modulo_inst() difference() {
    union() {
        clip(36, 34);
        translate([0, 3.1, -20]) rotate([-90, 0, 0]) cylinder(d = 8, h = 4);
    }
    translate([0, 3.5, -20]) rotate([-90, 0, 0]) cylinder(d = 2.8, h = 10);
    for (sx = [-13, 13]) translate([sx - 1.5, -1, -30]) cube([3, 6, 4.5]);   // abraçadeira
}

// Estrobo: dissipador 40x40 com LED COB 10 W voltado para baixo (imprimir em PETG)
HS = 40.6;
module suporte_estrobo_inst() difference() {
    union() {
        clip(56, 20);
        translate([-28, 3.1, -3]) cube([56, 56, 3]);
        translate([0, 3.2 + 30, 0]) difference() {
            translate([-HS/2 - 2, -HS/2 - 2, 0]) cube([HS + 4, HS + 4, 6]);
            translate([-HS/2, -HS/2, -1]) cube([HS, HS, 8]);
        }
        translate([0, 3.2 + 30, -18]) difference() {
            translate([-22, -22, 0]) cube([44, 44, 15.1]);
            translate([-20, -20, -1]) cube([40, 40, 17]);
        }
        for (sx = [-27, 25]) translate([sx, 0, 0]) rotate([90, 0, 90])
            linear_extrude(2) polygon([[3.1, -20], [3.1, -2.9], [20, -2.9]]);
    }
    translate([-17, 3.2 + 30 - 17, -4]) cube([34, 34, 6]);
}

// =====================================================================
//  CERCA (perimetro das paredes externas - so baixa tensao na maquete)
// =====================================================================
FIO_D = 1.6;                 // furo para fio de cobre/aco de ate 1 mm
FIO_Z = [12, 21];            // alturas dos fios acima do topo da parede
module isolador_cerca_inst() difference() {
    union() {
        clip(10, 12);
        translate([-2.5, -3.7, 2.3]) cube([5, 5, 22.1]);
    }
    for (z = FIO_Z) translate([-6, -1.2, z]) rotate([0, 90, 0]) cylinder(d = FIO_D, h = 12, $fn = 16);
}
// placa de identificacao (exigida para cerca em perimetro civil) - fica do lado de fora
module placa_cerca_inst() {
    translate([0, -2.4, 0]) mirror([0, 1, 0]) clip(40, 6);           // ponte invertida: aba longa por fora
    translate([-20, -8.6, -26]) cube([40, 3.1, 24]);
    translate([0, -8.59, -9]) rotate([90, 0, 0]) linear_extrude(0.8)
        text("CERCA", size = 7, halign = "center", valign = "center", font = "Liberation Sans:style=Bold");
    translate([0, -8.59, -19.5]) rotate([90, 0, 0]) linear_extrude(0.8)
        text("ELÉTRICA", size = 5.5, halign = "center", valign = "center", font = "Liberation Sans:style=Bold");
}

// =====================================================================
//  TAPETE COM FSR402 (pisada na entrada do Z4)
// =====================================================================
module tapete_fsr_base() difference() {
    union() {
        translate([-30, -30, 0]) cube([60, 60, 5]);
        for (sx = [-24, 24], sy = [-24, 24]) translate([sx, sy, 0]) cylinder(d = 4, h = 11);
    }
    translate([0, 0, 4.2]) cylinder(d = 19, h = 2);                 // FSR (18,3 mm)
    translate([-4, -31, 4.0]) cube([8, 31, 2]);                     // rabicho
    for (sx = [-20, 20], sy = [-20, 20]) translate([sx, sy, -1]) {
        cylinder(d = 3.4, h = 7);
        translate([0, 0, 2.8]) cylinder(d = 6.2, h = 5);            // cabeca do M3
    }
}
module tapete_fsr_tampa() difference() {
    union() {
        translate([-28, -28, 0]) cube([56, 56, 2.4]);
        translate([0, 0, 2.39]) cylinder(d = 10, h = 1.6);           // pressiona o FSR
    }
    for (sx = [-24, 24], sy = [-24, 24]) translate([sx, sy, -1]) cylinder(d = 4.8, h = 5);
    for (i = [-20:5:20]) translate([i - 0.6, -26, -0.01]) cube([1.2, 52, 0.6]);   // textura
}

// =====================================================================
//  PECA DE TESTE (imprima antes de tudo: ~40 min)
// =====================================================================
module teste_encaixe() {
    difference() {                                                       // bloco com encaixe, trilho e M3
        union() {
            linear_extrude(DK) difference() {
                square([44, 40]);
                translate([44, 20]) rotate(180) socket2d();
                translate([12, 30]) circle(d = 3.3);
            }
            translate([4, 4, 0]) cube([24, RAIL_W, DK + RAIL_H]);
            translate([4, 4 + RAIL_W + SLOT, 0]) cube([24, RAIL_W, DK + RAIL_H]);
        }
        translate([12, 18, -0.01]) cylinder(d = 8.2, h = 3);
    }
    translate([60, 20, 0]) chave();
    translate([80, 0, 0]) cube([20, 12, WT]);                            // tira de parede
    translate([80, 20, 0]) difference() {                                // painel keystone
        cube([30, 30, WT]);
        translate([15 - KS_W/2, 15 - KS_H/2, -1]) cube([KS_W, KS_H, WT + 2]);
        translate([4, 2, KS_PANEL]) cube([22, 26, 2]);
    }
    translate([125, 15, 0]) pe();
}

// =====================================================================
//  MONTAGEM (so para visualizar)
// =====================================================================
ROOMS = [[90, [-GAP/2,  GAP/2], "porta",  "janela"],   // Z1 noroeste
         [0,  [ GAP/2,  GAP/2], "janela", "porta"],    // Z2 nordeste
         [180,[-GAP/2, -GAP/2], "porta",  "janela"],   // Z3 sudoeste
         [-90,[ GAP/2, -GAP/2], "janela", "porta"]];   // Z4 sudeste

module wall_on(w, L, tipo) {
    a = w[0]; b = w[1]; ang = atan2(b[1] - a[1], b[0] - a[0]);
    translate([a[0], a[1], DK]) rotate(ang) translate([-PD + CL, WT/2, 0]) rotate([90, 0, 0]) parede(L, tipo);
}

module on_wall(w, t) {
    a = w[0]; b = w[1]; ang = atan2(b[1] - a[1], b[0] - a[0]); p = a + t*(b - a);
    translate([p[0], p[1], DK + HW]) rotate(ang) translate([0, -1.2, 0]) rotate(180) children();
}

module montagem() {
    for (i = [0:3]) translate([ROOMS[i][1][0], ROOMS[i][1][1], FOOT]) rotate(ROOMS[i][0]) {
        color("Gainsboro") piso_body(i + 1);
        color("WhiteSmoke") {
            wall_on(W_TOP, L_EXT, ROOMS[i][2]);
            wall_on(W_RIGHT, L_EXT, ROOMS[i][3]);
            wall_on(W_BOT, L_INT, "lisa");
            wall_on(W_LEFT, L_INT, "lisa");
        }
        color("DarkOrange") for (w = [W_TOP, W_RIGHT], t = [0.06, 0.5, 0.94]) on_wall(w, t) isolador_cerca_inst();
        if (i == 2) color("Gold") on_wall(W_RIGHT, 0.24) placa_cerca_inst();
        if (i == 3) color("Gold") on_wall(W_TOP, 0.24) placa_cerca_inst();
    }
    color("Peru") for (z = FIO_Z) translate([0, 0, FOOT + DK + HW + z]) for (a = [0:90:270]) rotate(a)
        translate([-(T - E + GAP/2), T - E + GAP/2, 0]) rotate([0, 90, 0]) cylinder(d = 1, h = 2*(T - E + GAP/2), $fn = 8);
    color("MediumPurple") hub();
    translate([-T - GAP/2, GRID + GAP/2, FOOT]) color("Thistle") base_eletronica();
    translate([GAP/2, GRID + GAP/2, FOOT]) color("LightSteelBlue") base_potencia();
    translate([-T/2 - GAP/2, GRID + 70, FOOT + DK]) color("SeaGreen") bandeja_basys();
}
// =====================================================================
//  SELETOR
// =====================================================================
if (part == "piso")                   piso();
if (part == "parede_interna")         parede(L_INT, "lisa");
if (part == "parede_externa_porta")   parede(L_EXT, "porta");
if (part == "parede_externa_janela")  parede(L_EXT, "janela");
if (part == "porta")                  porta();
if (part == "chave")                  chave();
if (part == "pe")                     pe();
if (part == "hub")                    hub();
if (part == "tampa_hub")              translate([0, 0, 2]) rotate([180, 0, 0]) tampa_hub();
if (part == "base_eletronica")        base_eletronica();
if (part == "base_agua")              base_agua();
if (part == "base_potencia")          base_potencia();
if (part == "isolador_cerca")         print_side(10) isolador_cerca_inst();
if (part == "placa_cerca")            print_side(40) placa_cerca_inst();
if (part == "bandeja_basys")          bandeja_basys();
if (part == "suporte_pir")            print_side(40) suporte_pir_inst();
if (part == "capuz_pir")              capuz_pir();
if (part == "suporte_ultrassom")      print_side(56) suporte_ultrassom_inst();
if (part == "suporte_laser")          print_side(30) translate([2, 0, 0]) suporte_laser_inst();
if (part == "suporte_ldr")            print_up(0) suporte_ldr_inst();
if (part == "suporte_modulo")         print_side(36) suporte_modulo_inst();
if (part == "suporte_estrobo")        print_side(56) suporte_estrobo_inst();
if (part == "tapete_fsr_base")        tapete_fsr_base();
if (part == "tapete_fsr_tampa")       tapete_fsr_tampa();
if (part == "teste_encaixe")          teste_encaixe();
if (part == "montagem")               montagem();

// ---------- visualizacao da parede com porta, reed e barreira (so para conferir) ----------
module em_pe() translate([0, -WT, -HW]) mirror([0, 1, 0]) rotate([90, 0, 0]) children();
module vis_porta() {
    L = L_EXT; xd0 = L/2 - DW/2; xd1 = L/2 + DW/2;
    color("WhiteSmoke") em_pe() parede(L, "porta");
    color("LightGray") em_pe() translate([xd0 + 0.5, SILL + 0.5, 0]) porta_inst();
    color("White") translate([xd1 + 1.9, FR - WT, -HW + MC_Y_WALL - MC_L/2]) cube([MC_W, MC_H, MC_L]);           // sensor MC-38
    color("White") translate([xd0 + 0.5 + DDW - 0.5 - MC_W, DT - WT - 0.6, -HW + SILL + 0.5 + MC_Y_DOOR - MC_L/2]) cube([MC_W, MC_H, MC_L]);  // ima MC-38
    color("SteelBlue") translate([xd0 - 30, 0, 0]) suporte_laser_inst();
    color("SteelBlue") translate([xd1 + 50, 0, 0]) suporte_ldr_inst();
    color("Red") translate([xd0 - 18, BEAM_Y, BEAM_Z]) rotate([0, 90, 0]) cylinder(d = 1, h = (xd1 + 22) - (xd0 - 18), $fn = 8);
}
if (part == "vis_porta") vis_porta();

// =====================================================================
//  BERCO DA ESP32 (G4: espaco proprio para a ESP32, aparafusa na grade
//  de furos M3 da base_eletronica ou de qualquer base)
//  Placa com os pinos para baixo, apoiada so pelas pontas: os conectores
//  dupont ficam livres por baixo e os fios saem pelas laterais abertas.
//  Ponta da antena entra sob a trava; ponta do USB fica no apoio
//  (um pingo de cola quente ou fita dupla-face segura).
// =====================================================================
ESP_L = 55.5;   // comprimento da placa (DevKit 38 pinos ~54,4; 30 pinos ~51,5): meca e ajuste
ESP_H = 22;     // altura do apoio: espaco para os conectores dupont por baixo
ESP_T = 1.6;    // espessura da placa
module berco_esp32() difference() {
    union() {
        translate([-(ESP_L/2 + 8), -18, 0]) cube([ESP_L + 16, 36, 3]);                      // base
        translate([-(ESP_L/2 + 8), -9, 0]) cube([10.5, 18, ESP_H + ESP_T + 0.4 + 2]);       // ponta da antena (com trava)
        translate([ESP_L/2 - 2.5, -9, 0]) cube([2.5, 18, ESP_H]);                           // apoio da ponta do USB
        translate([ESP_L/2, -9, 0]) cube([8, 18, ESP_H - 7]);                                // mais baixo: livre p/ o plugue USB
    }
    translate([-ESP_L/2 - 0.6, -9.5, ESP_H]) cube([3.1 + 0.01, 19, ESP_T + 0.4]);           // fenda sob a trava
    for (sx = [-20, 20]) translate([sx, 0, -1]) cylinder(d = 3.4, h = 5);                     // M3 na grade de 20 mm
    translate([-ESP_L/2 - 6, -12, 2.99]) linear_extrude(0.8) text("ANTENA", size = 3.2, font = "Liberation Sans:style=Bold");
}
if (part == "berco_esp32") berco_esp32();

// =====================================================================
//  VISUALIZACAO: cada sensor montado no seu suporte (so para conferir)
//  Parede cinza = qualquer parede (topo em z = 0, comodo em y > 0).
// =====================================================================
module rotulo(t, x, y) color("Black") translate([x, y, -HW + 0.2]) linear_extrude(0.6)
    text(t, size = 8, halign = "center", font = "Liberation Sans:style=Bold");
module placa(c, p, s) color(c) translate(p) cube(s);

module vis_sensores() {
    color("Gainsboro") translate([-45, -WT, -HW]) cube([400, WT, HW]);                       // parede
    color("WhiteSmoke") translate([-45, -WT, -HW - 2]) cube([400, 110, 2]);                  // piso

    // PIR HC-SR501 na frente dos espacadores de 16 mm; capuz sobre a lente
    color("SteelBlue") suporte_pir_inst();
    placa("ForestGreen", [-16, 19.1, -32], [32, 1.6, 24]);
    color("White") translate([0, 20.7, -20]) rotate([-90, 0, 0]) { cylinder(d = 23, h = 4); translate([0, 0, 4]) sphere(d = 22); }
    color("Orange", 0.55) translate([0, 20.7, -20]) rotate([-90, 0, 0]) capuz_pir();

    // HC-SR04 desce por cima entre os trilhos; pinos atravessam a prateleira
    translate([80, 0, 0]) {
        color("SteelBlue") suporte_ultrassom_inst();
        placa("RoyalBlue", [-22.5, HC_Y + HC_T - 1.6, -32.2], [45, 1.6, 20]);
        for (cx = [-15, -4, 11]) color("Black") translate([cx, HC_Y, -28]) cube([5, HC_T - 1.6, 9]);   // CIs de tras
        for (sx = [-13.5, 13.5]) color("Silver") translate([sx, HC_Y + HC_T, -22.2]) rotate([-90, 0, 0]) cylinder(d = 16, h = 12);
        for (i = [0:3]) color("Gold") translate([-3.8 + i*2.54, HC_Y + 0.8, -38]) cube([0.6, 0.6, 6]);
    }

    // Modulo generico (som KY-038, vibracao SW-420, comparador do FSR): M3 em cima, abracadeira embaixo
    translate([155, 0, 0]) {
        color("SteelBlue") suporte_modulo_inst();
        placa("RoyalBlue", [-7, 7.1, -50], [14, 1.6, 34]);
        color("Silver") translate([0, 7.1, -20]) rotate([-90, 0, 0]) cylinder(d = 5.5, h = 3);   // cabeca do M3
        color("Black") translate([-14, 8.7, -29.2]) cube([28, 0.8, 3]);                          // abracadeira
        for (i = [0:2]) color("Gold") translate([-2.5 + i*2.54, 7.6, -56]) cube([0.6, 0.6, 6]);
    }

    // Tapete do FSR no piso (vista explodida: tampa levantada)
    translate([245, 45, -HW]) {
        color("SteelBlue") tapete_fsr_base();
        color("Black") translate([0, 0, 4.3]) cylinder(d = 18.3, h = 0.4);
        color("Black") translate([-3, -40, 4.3]) cube([6, 40, 0.4]);
        color("LightSteelBlue", 0.8) translate([0, 0, 22]) tapete_fsr_tampa();
    }

    // Berco da ESP32 (vai na base_eletronica)
    translate([325, 45, -HW]) {
        color("SteelBlue") berco_esp32();
        placa("DimGray", [-ESP_L/2, -14, ESP_H], [ESP_L, 28, ESP_T]);
        color("Silver") translate([-ESP_L/2 + 1, -9, ESP_H + ESP_T]) cube([18, 18, 3]);
        for (sy = [-12.7, 12.7], i = [0:18]) color("Gold") translate([-ESP_L/2 + 4 + i*2.54, sy, ESP_H - 8]) cube([0.6, 0.6, 8]);
    }
}
if (part == "vis_sensores") {
    rotate([0, 0, 180]) vis_sensores();   // girada: comodo voltado para a camera
    rotulo("PIR", 0, -62); rotulo("ULTRASSOM", -80, -62); rotulo("MODULO", -155, -62);
    rotulo("TAPETE FSR", -245, -98); rotulo("ESP32", -325, -98);
}

// barreira com as placas no lugar
module vis_barreira() {
    vis_porta();
    xd0 = L_EXT/2 - DW/2; xd1 = L_EXT/2 + DW/2;
    zs = BEAM_Z - KY_H - 1.6;
    translate([xd0 - 30, 0, 0]) {                                                              // KY-008 deitado
        placa("Crimson", [-13.7, BEAM_Y - KY_W/2, zs], [KY_L, KY_W, 1.6]);
        color("Gold") translate([-2, BEAM_Y, BEAM_Z]) rotate([0, 90, 0]) cylinder(d = KY_D, h = 13);
    }
    translate([xd1 + 50, 0, 0]) {                                                              // modulo LDR em pe
        zb = BEAM_Z - 2.5;
        placa("RoyalBlue", [-1.6, BEAM_Y - LDR_W/2, zb], [1.6, LDR_W, LDR_L]);
        color("Peru") translate([-1.6, BEAM_Y, BEAM_Z]) rotate([0, -90, 0]) cylinder(d = 5, h = LDR_UP);
    }
}
if (part == "vis_barreira") vis_barreira();

// ultrassom de perto: a placa entra por cima, entre os trilhos (vista explodida)
module vis_ultrassom() {
    color("Gainsboro") translate([-45, -WT, -HW]) cube([90, WT, HW]);
    color("SteelBlue") suporte_ultrassom_inst();
    translate([0, 0, 40]) {
        placa("RoyalBlue", [-22.5, HC_Y + HC_T - 1.6, -32.2], [45, 1.6, 20]);
        for (cx = [-15, -4, 11]) color("Black") translate([cx, HC_Y, -28]) cube([5, HC_T - 1.6, 9]);   // CIs de tras
        for (sx = [-13.5, 13.5]) color("Silver") translate([sx, HC_Y + HC_T, -22.2]) rotate([-90, 0, 0]) cylinder(d = 16, h = 12);
        for (i = [0:3]) color("Gold") translate([-3.8 + i*2.54, HC_Y + 0.8, -38]) cube([0.6, 0.6, 6]);
    }
    color("Red") translate([0, 30, 20]) rotate([180, 0, 0]) { cylinder(d = 2.5, h = 22); translate([0, 0, 22]) cylinder(d1 = 7, d2 = 0, h = 8); }
}
if (part == "vis_ultrassom") rotate([0, 0, 180]) vis_ultrassom();

// corte visto de cima, na altura do meio da placa: canal, batentes e folgas
if (part == "corte_ultrassom") {
    color("SteelBlue") projection(cut = true) translate([0, 0, 22]) suporte_ultrassom_inst();
    color("Gainsboro") translate([-30, -WT]) square([60, WT]);
    color("RoyalBlue") translate([-22.5, HC_Y + HC_T - 1.6]) square([45, 1.6]);
    for (cx = [-15, -4, 11]) color("Black") translate([cx, HC_Y]) square([5, HC_T - 1.6]);
    for (sx = [-13.5, 13.5]) color("Silver") translate([sx - 8, HC_Y + HC_T]) square([16, 12]);
}

// =====================================================================
//  KITS DE PAREDES EM PE (8 paredes por mesa, ligadas por pontes finas)
//  Imprimir com aba (brim) de 5 mm. Depois, quebrar as pontes com alicate.
// =====================================================================
TIE_X = [12, 45];            // distancia das pontes ate cada ponta (fora de porta e janela)
TIE_Z = [25, 55, 90];        // alturas das pontes
module ponte(len) translate([-0.6, 0, 0]) cube([1.2, len, 3]);
module kit_paredes(L, tipos, p) {
    n = len(tipos);
    translate([0, (n - 1)*p + FR + 2.1, 0]) {
        for (i = [0:n-1]) translate([0, -i*p, 0]) rotate([90, 0, 0]) parede(L, tipos[i]);
        for (i = [0:n-2], x = [TIE_X[0], TIE_X[1], L - TIE_X[1], L - TIE_X[0]], z = TIE_Z)
            translate([x, -(i + 1)*p - 0.2, z]) ponte(p - WT + 0.4);
    }
}
if (part == "kit_paredes_internas") kit_paredes(L_INT, ["lisa","lisa","lisa","lisa","lisa","lisa","lisa","lisa"], 10);
if (part == "kit_paredes_externas") kit_paredes(L_EXT, ["porta","janela","porta","janela","porta","janela","porta","janela"], 13);
// meio kit = paredes de 2 comodos (ex.: Z1 + Z2), para quem tem pouco filamento no rolo
if (part == "kit_paredes_internas_meio") kit_paredes(L_INT, ["lisa","lisa","lisa","lisa"], 10);
if (part == "kit_paredes_externas_meio") kit_paredes(L_EXT, ["porta","janela","porta","janela"], 13);

// =====================================================================
//  DIAGRAMAS DE MONTAGEM (so para conferir): montado a esquerda,
//  explodido a direita, setas vermelhas = sentido de encaixe
// =====================================================================
module seta(p, dir, len = 18) color("Red") translate(p)
    rotate(dir == "-y" ? [90, 0, 0] : dir == "+y" ? [-90, 0, 0] : dir == "-z" ? [180, 0, 0] : [0, 0, 0]) {
        cylinder(d = 1.6, h = len - 5); translate([0, 0, len - 5]) cylinder(d1 = 5, d2 = 0, h = 5);
    }
module parede_vis(w) color("Gainsboro") translate([-w/2, -WT, -HW + 30]) cube([w, WT, HW - 30]);
module m3(p, rot = [-90, 0, 0], l = 10) color("Silver") translate(p) rotate(rot) {
    cylinder(d = 5.5, h = 2.5); translate([0, 0, -l]) cylinder(d = 3, h = l);
}

// PIR: placa nos 2 pinos (M2 ou ponta amassada), capuz por pressao na lente
module pir_placa(dy) translate([0, dy, 0]) {
    difference() {
        placa("ForestGreen", [-16, 19.1, -32], [32, 1.6, 24]);
        for (sx = [-14, 14]) translate([sx, 18, -20]) rotate([-90, 0, 0]) cylinder(d = 2.2, h = 4);
    }
    color("White") translate([0, 20.7, -20]) rotate([-90, 0, 0]) { cylinder(d = 23, h = 4); translate([0, 0, 4]) sphere(d = 22); }
    color("Black") translate([-8, 15.5, -31]) cube([16, 3.6, 4]);          // conector atras
    color("Orange") for (sx = [-9, 9]) translate([sx, 13, -12]) rotate([-90, 0, 0]) cylinder(d = 5, h = 6);   // potenciometros atras
}
module mont_pir() {
    parede_vis(60); color("SteelBlue") suporte_pir_inst(); pir_placa(0);
    color("Orange", 0.6) translate([0, 20.7, -20]) rotate([-90, 0, 0]) capuz_pir();
    translate([-75, 0, 0]) {
        parede_vis(60); color("SteelBlue") suporte_pir_inst(); pir_placa(30);
        for (sx = [-14, 14]) color("Silver") translate([sx, 62, -20]) rotate([90, 0, 0]) { cylinder(d = 3.8, h = 1.5); cylinder(d = 2, h = 8); }
        color("Orange", 0.6) translate([0, 95, -20]) rotate([-90, 0, 0]) capuz_pir();
        seta([0, 85, -2], "-y", 16); seta([-14, 52, -6], "-y", 16); seta([14, 52, -6], "-y", 16);
    }
}

// Modulo (SW-420 / KY-038 / LM393): M3 no ressalto + abracadeira embaixo
module modulo_placa(dy) translate([0, dy, 0]) {
    difference() {
        placa("RoyalBlue", [-7, 7.1, -50], [14, 1.6, 34]);
        translate([0, 6, -20]) rotate([-90, 0, 0]) cylinder(d = 3.2, h = 4);
    }
    color("DeepSkyBlue") translate([-3, 8.7, -40]) cube([6, 4, 6]);            // potenciometro
    for (i = [0:2]) color("Gold") translate([-2.8 + i*2.54, 7.6, -56]) cube([0.6, 0.6, 6]);
}
module mont_modulo() {
    parede_vis(50); color("SteelBlue") suporte_modulo_inst(); modulo_placa(0);
    m3([0, 8.7, -20]);
    color("Black") difference() { translate([-14.5, -0.5, -29.6]) cube([29, 10.2, 3.2]); translate([-12.8, 0.6, -31]) cube([25.6, 8.2, 6]); }
    translate([-65, 0, 0]) {
        parede_vis(50); color("SteelBlue") suporte_modulo_inst(); modulo_placa(22);
        m3([0, 45, -20]); seta([0, 42, -4], "-y", 14);
        color("Black") translate([-14.5, 40, -29.6]) cube([29, 1.2, 3.2]);
        seta([-8, 38, -36], "-y", 14);
    }
}

// Tapete FSR: base aparafusada no piso, FSR no rebaixo, tampa solta por cima
module mont_fsr() {
    color("WhiteSmoke") translate([-40, -40, -3]) cube([170, 80, 3]);
    color("SteelBlue") tapete_fsr_base();
    color("Black") translate([0, 0, 4.3]) cylinder(d = 18.3, h = 0.4);
    color("Black") translate([-3, -40, 4.3]) cube([6, 40, 0.4]);
    color("LightSteelBlue") translate([0, 0, 2.6 + 4.6]) tapete_fsr_tampa();
    translate([90, 0, 0]) {
        color("SteelBlue") tapete_fsr_base();
        for (sx = [-20, 20], sy = [-20, 20]) m3([sx, sy, 5], [0, 0, 0], 12);
        color("Black") translate([0, 0, 22]) cylinder(d = 18.3, h = 0.4);
        color("Black") translate([-3, -40, 22]) cube([6, 40, 0.4]);
        color("LightSteelBlue", 0.85) translate([0, 0, 45]) tapete_fsr_tampa();
        seta([0, 0, 40], "-z", 14); seta([0, 0, 19], "-z", 12); seta([-20, -20, 20], "-z", 10);
    }
}

// Reed MC-38: sensor no berco do batente, ima na porta (fita dupla-face)
module mont_reed() {
    vis_porta();
}

// ESP32: placa com os pinos para baixo, antena sob a trava, USB sobre o apoio
module esp_placa(dz) translate([0, 0, dz]) {
    placa("DimGray", [-ESP_L/2, -14, ESP_H], [ESP_L, 28, ESP_T]);
    color("Silver") translate([-ESP_L/2 + 1, -9, ESP_H + ESP_T]) cube([18, 18, 3]);
    color("Silver") translate([ESP_L/2 - 6, -4, ESP_H + ESP_T]) cube([7, 8, 3]);
    for (sy = [-12.7, 12.7], i = [0:18]) color("Gold") translate([-ESP_L/2 + 4 + i*2.54, sy, ESP_H - 8]) cube([0.6, 0.6, 8]);
}
module mont_esp32() {
    color("WhiteSmoke") translate([-45, -25, -3]) cube([210, 50, 3]);
    color("SteelBlue") berco_esp32(); esp_placa(0);
    for (sx = [-20, 20]) m3([sx, 0, 3], [0, 0, 0], 6);
    translate([105, 0, 0]) {
        color("SteelBlue") berco_esp32(); esp_placa(30);
        color("Red") translate([-ESP_L/2 - 2, 0, ESP_H + 31]) rotate([0, 135, 0]) { cylinder(d = 1.6, h = 22); translate([0, 0, 22]) cylinder(d1 = 5, d2 = 0, h = 5); }
        seta([ESP_L/2 - 4, 0, ESP_H + 46], "-z", 16);
    }
}
if (part == "mont_pir")    rotate([0, 0, 180]) mont_pir();
if (part == "mont_modulo") rotate([0, 0, 180]) mont_modulo();
if (part == "mont_fsr")    mont_fsr();
if (part == "mont_reed")   mont_reed();
if (part == "mont_esp32")  mont_esp32();

// conferencia: o que sobra do piso em cima dos encaixes (deve ser vazio)
if (part == "teste_encaixe_livre") intersection() {
    piso_body(1);
    translate([0, 0, DK + 0.05]) linear_extrude(HW) place_sockets(T, T, SOCK_L, SOCK_L) socket2d();
}
