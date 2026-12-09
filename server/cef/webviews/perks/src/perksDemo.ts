import type { Perk, PerksMenu } from "./types";

function perk(p: Partial<Perk> & Pick<Perk, "key" | "name" | "branch">): Perk {
  return {
    desc: "",
    kind: 0,
    state: 0,
    price: 0,
    progress: 0,
    needed: 0,
    req: "",
    active: false,
    order: 0,
    ...p,
  };
}

const demo: PerksMenu = {
  cycle: 3,
  money: 18500,
  swap: "ok",
  swapSecs: 15,
  loaded: true,
  slots: ["wolverine", "cali", ""],
  perks: [
    perk({ key: "cali", name: "Cali", branch: 0, state: 2, price: 6000, progress: 15, needed: 15, order: 10, desc: "Tus cuchillazos hacen el doble de dano.", req: "Mata a 15 jugadores en este ciclo" }),
    perk({ key: "john_wick", name: "John Wick", branch: 0, state: 1, price: 10000, progress: 30, needed: 30, order: 20, desc: "Pistolas +30% de dano, el resto de armas de fuego -15%.", req: "Mata a 30 jugadores en este ciclo" }),
    perk({ key: "adrenalina", name: "Adrenalina", branch: 0, state: 1, price: 9000, progress: 28, needed: 25, order: 30, desc: "Cada kill te devuelve 20 de vida.", req: "Mata a 25 jugadores en este ciclo" }),
    perk({ key: "caitlyn", name: "Caitlyn", branch: 0, state: 0, price: 14000, progress: 28, needed: 40, order: 40, desc: "El francotirador hace 25% mas de dano.", req: "Mata a 40 jugadores en este ciclo" }),
    perk({ key: "carronero", name: "Carronero", branch: 0, state: 2, price: 5000, progress: 28, needed: 10, order: 50, desc: "Cada kill te recarga municion del arma que llevas.", req: "Mata a 10 jugadores en este ciclo" }),
    perk({ key: "wolverine", name: "Wolverine", branch: 1, state: 2, price: 12000, progress: 5, needed: 5, order: 10, desc: "Quieto y sin recibir dano 4 s, regeneras 2 de vida por segundo.", req: "Captura 5 zonas en este ciclo" }),
    perk({ key: "human_torch", name: "Human Torch", branch: 1, state: 1, price: 6000, progress: 5, needed: 3, order: 20, desc: "El fuego no te hace dano.", req: "Captura 3 zonas en este ciclo" }),
    perk({ key: "iron_bones", name: "Iron Bones", branch: 1, state: 1, price: 5000, progress: 28, needed: 5, order: 30, desc: "Las caidas no te hacen dano.", req: "Mata a 5 jugadores en este ciclo" }),
    perk({ key: "kevlar", name: "Kevlar", branch: 1, state: 0, price: 8000, progress: 2, needed: 4, order: 40, desc: "Spawneas con una placa de armadura extra.", req: "Captura 4 zonas en este ciclo" }),
    perk({ key: "ultimo_aliento", name: "Ultimo Aliento", branch: 1, state: 0, price: 15000, progress: 1, needed: 2, order: 50, desc: "Bajo 20 de vida recibes 40% menos dano por 5 s. Recarga 2 min.", req: "Gana 2 eventos de temporada con tu clan" }),
    perk({ key: "punisher", name: "Punisher", branch: 2, state: 0, price: 25000, progress: 1, needed: 4, order: 10, desc: "Pulsa H: inmune a las balas 15 s. Recarga 5 min.", req: "Gana 4 eventos de temporada con tu clan" }),
    perk({ key: "anti_explosivos", name: "Anti Explosivos", branch: 2, state: 0, price: 20000, progress: 1, needed: 3, order: 20, desc: "Ningun explosivo te hace dano: C4, bombardeos, morteros y granadas.", req: "Gana 3 eventos de temporada con tu clan" }),
    perk({ key: "sanador", name: "Sanador", branch: 2, state: 0, price: 7000, progress: 5, needed: 6, order: 30, desc: "Tus /curar tambien dan 25 de chaleco.", req: "Captura 6 zonas en este ciclo" }),
    perk({ key: "manada", name: "Manada", branch: 1, kind: 1, active: true, order: 100, desc: "5 o mas miembros de tu clan activos: spawneas con 120 de vida." }),
    perk({ key: "territorio", name: "Territorio", branch: 1, kind: 1, active: false, order: 110, desc: "Dentro de una zona de tu clan regeneras 1 de vida cada 3 s." }),
    perk({ key: "lobo_solitario", name: "Lobo Solitario", branch: 0, kind: 1, active: false, order: 120, desc: "Sin companeros de clan a 60 m: +10% de dano." }),
  ],
};

export const PERKS_DEMO = JSON.stringify(demo);
