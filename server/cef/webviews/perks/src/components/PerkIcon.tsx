const PATHS: Record<string, string> = {
  cali: "M4 20 L14 10 M14 10 L20 4 L18 10 L14 10 M6 18 L8 20",
  john_wick: "M3 9 H17 L19 7 H21 V11 H15 L13 15 H10 L11 11 H3 Z",
  adrenalina: "M12 20 C5 14 3 11 3 8 A4 4 0 0 1 12 6 A4 4 0 0 1 21 8 C21 11 19 14 12 20 Z M11 9 L9 13 H12 L11 17",
  caitlyn: "M12 3 V8 M12 16 V21 M3 12 H8 M16 12 H21 M12 12 m-5 0 a5 5 0 1 0 10 0 a5 5 0 1 0 -10 0",
  carronero: "M7 21 V10 L9 6 L11 10 V21 Z M13 21 V10 L15 6 L17 10 V21 Z",
  wolverine: "M6 4 L8 20 M12 3 V20 M18 4 L16 20",
  human_torch: "M12 3 C15 8 18 10 18 14 A6 6 0 0 1 6 14 C6 11 8 9 9 7 C10 10 11 11 12 11 C12 8 11 6 12 3 Z",
  iron_bones: "M7 5 A2 2 0 1 0 5 7 L17 19 A2 2 0 1 0 19 17 L7 5 Z",
  kevlar: "M12 3 L20 6 V12 C20 16 16 19 12 21 C8 19 4 16 4 12 V6 Z",
  ultimo_aliento: "M2 12 H7 L9 7 L12 17 L14 10 L16 12 H22",
  punisher: "M12 3 C7 3 4 6 4 11 C4 14 6 15 7 16 V20 H17 V16 C18 15 20 14 20 11 C20 6 17 3 12 3 Z M9 11 h0.01 M15 11 h0.01 M10 20 V17 M14 20 V17",
  anti_explosivos: "M11 8 A6 6 0 1 0 13 8 M12 8 V5 L15 3 M4 4 L20 20",
  sanador: "M10 4 H14 V10 H20 V14 H14 V20 H10 V14 H4 V10 H10 Z",
  manada: "M8 10 a3 3 0 1 0 0.01 0 M16 10 a3 3 0 1 0 0.01 0 M3 20 C3 16 5 14 8 14 C11 14 13 16 13 20 M11 20 C11 16 13 14 16 14 C19 14 21 16 21 20",
  territorio: "M5 21 V4 M5 4 H17 L14 8 L17 12 H5",
  lobo_solitario: "M4 20 L6 10 L4 4 L9 7 H15 L20 4 L18 10 L20 20 L12 16 Z",
};

type Props = { perkKey: string; color: string; size?: number; x?: number; y?: number };

export default function PerkIcon({ perkKey, color, size = 24, x, y }: Props) {
  const d = PATHS[perkKey] || "M12 4 V20 M4 12 H20";
  return (
    <svg x={x} y={y} width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden>
      <path d={d} stroke={color} strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}
