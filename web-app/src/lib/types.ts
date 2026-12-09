export type TopCategory = "kills" | "captures" | "score" | "money" | "playtime";

export interface TopRow {
  name: string;
  value: number;
  deaths?: number;
}

export interface TopsData {
  kills: TopRow[];
  captures: TopRow[];
  score: TopRow[];
  money: TopRow[];
  playtime: TopRow[];
}
