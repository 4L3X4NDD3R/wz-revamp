export interface ServerInfo {
  password: boolean;
  players: number;
  maxPlayers: number;
  hostname: string;
  gamemode: string;
  language: string;
}

export interface OnlinePlayer {
  name: string;
  score: number;
}

export interface ServerStatus {
  online: boolean;
  info: ServerInfo | null;
  players: OnlinePlayer[];
  queriedAt: number;
}
