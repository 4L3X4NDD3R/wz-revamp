export type PerkState = 0 | 1 | 2;

export type Perk = {
  key: string;
  name: string;
  desc: string;
  branch: number;
  kind: number;
  state: PerkState;
  price: number;
  progress: number;
  needed: number;
  req: string;
  active: boolean;
  order: number;
};

export type SwapState = "ok" | "window_closed" | "canon";

export type PerksMenu = {
  cycle: number;
  money: number;
  swap: SwapState;
  swapSecs: number;
  loaded: boolean;
  slots: string[];
  perks: Perk[];
};

export const STATE_LOCKED = 0;
export const STATE_AVAILABLE = 1;
export const STATE_OWNED = 2;

export const KIND_PASSIVE = 1;

export const BRANCHES = [
  { id: 0, label: "Combate", color: "#c0574a" },
  { id: 1, label: "Supervivencia", color: "#8fae5f" },
  { id: 2, label: "Táctica", color: "#d6a34a" },
] as const;

export function branchColor(branch: number): string {
  const b = BRANCHES.find((x) => x.id === branch);
  return b ? b.color : "#e6dfc8";
}

export function branchLabel(branch: number): string {
  const b = BRANCHES.find((x) => x.id === branch);
  return b ? b.label : "";
}

export function parseMenu(raw: string): PerksMenu | null {
  try {
    const data = JSON.parse(raw) as PerksMenu;
    if (!data || !Array.isArray(data.perks) || !Array.isArray(data.slots)) return null;
    return data;
  } catch {
    return null;
  }
}

export function formatMoney(value: number): string {
  return "$" + Math.max(0, Math.floor(value)).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}
