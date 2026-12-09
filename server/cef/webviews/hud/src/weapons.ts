/** GTA weapon id -> short name shown on the HUD (ASCII, like the rest of the game text). */
const NAMES: Record<number, string> = {
  0: "Punos", 1: "Manopla", 2: "Palo de golf", 3: "Porra", 4: "Cuchillo", 5: "Bate", 6: "Pala", 7: "Taco",
  8: "Katana", 9: "Motosierra", 10: "Dildo", 11: "Dildo", 12: "Vibrador", 13: "Vibrador", 14: "Flores", 15: "Baston",
  16: "Granada", 17: "Gas", 18: "Molotov", 22: "Pistola 9mm", 23: "Silenciada", 24: "Desert Eagle", 25: "Escopeta",
  26: "Recortada", 27: "SPAS-12", 28: "Micro SMG", 29: "MP5", 30: "AK-47", 31: "M4", 32: "Tec-9", 33: "Rifle",
  34: "Francotirador", 35: "Lanzacohetes", 36: "Cohete buscador", 37: "Lanzallamas", 38: "Minigun", 39: "C4",
  40: "Detonador", 41: "Spray", 42: "Extintor", 43: "Camara", 44: "Vision nocturna", 45: "Vision termica", 46: "Paracaidas",
};

export function weaponName(id: number): string {
  return NAMES[id] ?? "";
}

/** Weapons that use ammo (melee, spray, parachute... show no counter). */
export function hasAmmo(id: number): boolean {
  return (id >= 16 && id <= 18) || (id >= 22 && id <= 39) || id === 41 || id === 42 || id === 43;
}
