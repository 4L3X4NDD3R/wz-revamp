import { useMemo } from "react";
import PerkIcon from "./PerkIcon";
import { BRANCHES, KIND_PASSIVE, STATE_AVAILABLE, STATE_OWNED, branchColor, formatMoney, type Perk } from "../types";

type Point = { x: number; y: number; parent: number };

const ROOT = { x: 500, y: 660 };
const NODE_R = 26;
const RING_R = 32;

// parent -1 is the branch hub.
const LAYOUT: Record<number, { hub: { x: number; y: number }; nodes: Point[] }> = {
  1: {
    hub: { x: 330, y: 470 },
    nodes: [
      { x: 250, y: 380, parent: -1 },
      { x: 150, y: 300, parent: 0 },
      { x: 300, y: 270, parent: 0 },
      { x: 90, y: 185, parent: 1 },
      { x: 230, y: 160, parent: 2 },
    ],
  },
  2: {
    hub: { x: 500, y: 420 },
    nodes: [
      { x: 430, y: 320, parent: -1 },
      { x: 570, y: 320, parent: -1 },
      { x: 500, y: 210, parent: 0 },
      { x: 430, y: 110, parent: 2 },
      { x: 570, y: 110, parent: 2 },
    ],
  },
  0: {
    hub: { x: 670, y: 470 },
    nodes: [
      { x: 750, y: 380, parent: -1 },
      { x: 850, y: 300, parent: 0 },
      { x: 700, y: 270, parent: 0 },
      { x: 910, y: 185, parent: 1 },
      { x: 770, y: 160, parent: 2 },
    ],
  },
};

function curve(x1: number, y1: number, x2: number, y2: number): string {
  const my = (y1 + y2) / 2;
  return `M ${x1} ${y1} C ${x1} ${my}, ${x2} ${my}, ${x2} ${y2}`;
}

type Props = {
  perks: Perk[];
  slots: string[];
  selected: string;
  onSelect: (key: string) => void;
};

export default function PerkTree({ perks, slots, selected, onSelect }: Props) {
  const branches = useMemo(() => {
    return BRANCHES.map((b) => {
      const list = perks
        .filter((p) => p.branch === b.id && p.kind !== KIND_PASSIVE)
        .sort((a, c) => a.order - c.order)
        .slice(0, LAYOUT[b.id].nodes.length);
      const owned = list.filter((p) => p.state === STATE_OWNED).length;
      return { ...b, list, owned };
    });
  }, [perks]);

  return (
    <svg className="perks-tree" viewBox="0 0 1000 700" preserveAspectRatio="xMidYMid meet">
      <defs>
        {BRANCHES.map((b) => (
          <filter key={b.id} id={`glow-${b.id}`} x="-50%" y="-50%" width="200%" height="200%">
            <feGaussianBlur stdDeviation="4" result="blur" />
            <feMerge>
              <feMergeNode in="blur" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>
        ))}
      </defs>

      {branches.map((b) => {
        const layout = LAYOUT[b.id];
        const lit = b.owned > 0;
        return (
          <g key={`trunk-${b.id}`}>
            <path
              d={curve(ROOT.x + (b.id === 1 ? -6 : b.id === 0 ? 6 : 0), ROOT.y + 40, layout.hub.x, layout.hub.y)}
              stroke={lit ? b.color : "#262c21"}
              strokeWidth={lit ? 6 : 4}
              fill="none"
              filter={lit ? `url(#glow-${b.id})` : undefined}
            />
          </g>
        );
      })}

      {branches.map((b) => {
        const layout = LAYOUT[b.id];
        return b.list.map((p, i) => {
          const node = layout.nodes[i];
          const from = node.parent === -1 ? layout.hub : layout.nodes[node.parent];
          const owned = p.state === STATE_OWNED;
          const available = p.state === STATE_AVAILABLE;
          return (
            <path
              key={`edge-${p.key}`}
              d={curve(from.x, from.y, node.x, node.y)}
              stroke={owned ? b.color : available ? b.color : "#262c21"}
              strokeOpacity={owned ? 1 : available ? 0.55 : 1}
              strokeDasharray={available ? "6 6" : undefined}
              strokeWidth={owned ? 4 : 3}
              fill="none"
              filter={owned ? `url(#glow-${b.id})` : undefined}
            />
          );
        });
      })}

      {branches.map((b) => {
        const layout = LAYOUT[b.id];
        const lit = b.owned > 0;
        const labelY = layout.hub.y + 62;
        return (
          <g key={`hub-${b.id}`}>
            <circle
              cx={layout.hub.x}
              cy={layout.hub.y}
              r={18}
              fill="#0f120d"
              stroke={lit ? b.color : "#3a4033"}
              strokeWidth={3}
              filter={lit ? `url(#glow-${b.id})` : undefined}
            />
            <circle cx={layout.hub.x} cy={layout.hub.y} r={6} fill={lit ? b.color : "#3a4033"} />
            <text
              x={layout.hub.x}
              y={labelY}
              textAnchor="middle"
              className="perks-branch-label"
              fill={lit ? b.color : "#a9a593"}
            >
              {b.label.toUpperCase()}
            </text>
            <text x={layout.hub.x} y={labelY + 24} textAnchor="middle" className="perks-branch-count" fill="#e6dfc8">
              {b.owned}/{b.list.length}
            </text>
          </g>
        );
      })}

      {branches.map((b) => {
        const layout = LAYOUT[b.id];
        return b.list.map((p, i) => {
          const node = layout.nodes[i];
          const owned = p.state === STATE_OWNED;
          const available = p.state === STATE_AVAILABLE;
          const slotIndex = slots.indexOf(p.key);
          const isSelected = selected === p.key;
          const ratio = p.needed > 0 ? Math.min(1, p.progress / p.needed) : 1;
          const circ = 2 * Math.PI * RING_R;
          const color = branchColor(p.branch);
          return (
            <g
              key={`node-${p.key}`}
              className={`perks-node${available ? " is-available" : ""}`}
              onClick={() => onSelect(p.key)}
            >
              {isSelected ? (
                <circle cx={node.x} cy={node.y} r={RING_R + 8} fill="none" stroke="#e6dfc8" strokeWidth={1.5} strokeDasharray="4 4" />
              ) : null}
              {!owned && !available ? (
                <>
                  <circle cx={node.x} cy={node.y} r={RING_R} fill="none" stroke="#1d2219" strokeWidth={3} />
                  <circle
                    cx={node.x}
                    cy={node.y}
                    r={RING_R}
                    fill="none"
                    stroke={color}
                    strokeOpacity={0.6}
                    strokeWidth={3}
                    strokeDasharray={`${circ * ratio} ${circ}`}
                    transform={`rotate(-90 ${node.x} ${node.y})`}
                  />
                </>
              ) : null}
              {available ? (
                <circle className="perks-pulse" cx={node.x} cy={node.y} r={RING_R} fill="none" stroke={color} strokeWidth={2} />
              ) : null}
              <circle
                cx={node.x}
                cy={node.y}
                r={NODE_R}
                fill={owned ? color : "#0f120d"}
                stroke={owned || available ? color : "#3a4033"}
                strokeWidth={3}
                filter={owned ? `url(#glow-${b.id})` : undefined}
              />
              <PerkIcon
                perkKey={p.key}
                color={owned ? "#0f120d" : available ? color : "#75776a"}
                size={26}
                x={node.x - 13}
                y={node.y - 13}
              />
              {slotIndex >= 0 ? (
                <g>
                  <circle cx={node.x + 20} cy={node.y - 20} r={10} fill="#e6dfc8" />
                  <text x={node.x + 20} y={node.y - 16} textAnchor="middle" className="perks-slot-badge">
                    {slotIndex + 1}
                  </text>
                </g>
              ) : null}
              {available ? (
                <text x={node.x} y={node.y + NODE_R + 22} textAnchor="middle" className="perks-node-price" fill={color}>
                  {formatMoney(p.price)}
                </text>
              ) : null}
            </g>
          );
        });
      })}
    </svg>
  );
}
