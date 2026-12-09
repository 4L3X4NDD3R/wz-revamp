// Dev preview only (?demo=chat): fake server traffic and a local T key.
import { pushChat, setChatEnabled, setChatOpen } from "./chatStore";

const SEED: [number, string][] = [
  [0xffffffff, "Bienvenido Andrew, ultima conexion: {D6A34A}2026-11-19 20:10:33"],
  [0xc0574aff, "Andrew se ha conectado al servidor (1 jugadores en linea)"],
  [0x8fae5fff, "[WZ] {E6DFC8}Has seleccionado la clase: {D6A34A}Asalto {E6DFC8}- usa /cc para cambiarla"],
  [0x8fae5fff, "[TOP] {E6DFC8}Capturadores: 1. Andrew (0) 2. WZ_Tester (0) 3. WZ_SinBarra3 (0)"],
  [0xc0574aff, "[WZ] {E6DFC8}No tienes permisos para usar este comando."],
];

const LIVE: [number, string][] = [
  [0x6f8452ff, "[R] {6F8452}[VIP] SGT Rocco:{EEEEEE} alguien tiene botiquin? estoy en el puente"],
  [0x0052ebff, "[G] Tano:{EEEEEE} vendo M4 de clan, mp"],
  [0x00fa60ff, "[A-CHAT] Admin_Lu:{EEEEEE} ojo con el que esta volando en LV"],
  [0xd6a34aff, "[PM] Kira (4): pasame la ubi de la zona"],
  [0xff1493ff, "[G] [VIP] Mara_Velez:{EEEEEE} gg los de Grove, buena captura"],
  [0x8fae5fff, "[ZONA] {E6DFC8}La zona {D6A34A}Puerto de Los Santos {E6DFC8}esta siendo capturada por {6F8452}OG"],
  [0xffffffff, "[R] {FFFFFF}Pibe_Nuevo:{EEEEEE} como se abre la mochila?"],
];

let started = false;

export function startChatDemo() {
  if (started) return;
  started = true;
  setChatEnabled(true);
  SEED.forEach(([c, t]) => pushChat(c, t));
  let i = 0;
  window.setInterval(() => {
    const [c, t] = LIVE[i % LIVE.length];
    pushChat(c, t);
    i++;
  }, 3500);

  // Stand-in for the server: T opens, "chat:send" echoes back like OnPlayerText.
  window.addEventListener("keydown", (e) => {
    const target = e.target as HTMLElement | null;
    if (target && target.tagName === "INPUT") return;
    if (e.key === "t" || e.key === "T" || e.key === "F6") {
      e.preventDefault();
      setChatOpen(true);
    }
  });
  (window as unknown as { __chatDemoSend: (msg: string) => void }).__chatDemoSend = (msg: string) => {
    if (msg.startsWith("/")) pushChat(0xc0574aff, "[WZ] {E6DFC8}Comando desconocido: " + msg);
    else pushChat(0x6f8452ff, "[R] {6F8452}Andrew:{EEEEEE} " + msg);
  };
}
