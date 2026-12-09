import { useSyncExternalStore } from "react";
import { cefEmit, cefOn } from "@shared/cef";

export type OdiGroup = "lore" | "intel" | "signal" | "archive";
export type OdiEventStatus = "announce" | "running" | "won" | "expired" | "cancelled";

export interface OdiEvent {
  key: number;
  type: string;
  title: string;
  status: OdiEventStatus;
  endsAt: number;
  detail: string;
}
export type OdiAccess = "full" | "partial" | "locked";

export interface OdiSession {
  operator: string;
  clanTag: string;
  accountId: string;
  seasonLabel: string;
  chapterLabel: string;
  seasonActive: boolean;
  openedAt: number;
}

export interface OdiItem {
  id: number;
  group: OdiGroup;
  code: string;
  title: string;
  classification: string;
  reliability: number;
  access: OdiAccess;
  seen: boolean;
  seasonName: string;
  exclusive: string;
}

export interface OdiFragment {
  order: number;
  unlocked: boolean;
  title: string;
  image: string;
  text: string;
}

export interface OdiDoc {
  id: number;
  code: string;
  title: string;
  classification: string;
  reliability: number;
  access: OdiAccess;
  fragTotal: number;
  body: string;
  fragments: OdiFragment[];
  status: "loading" | "streaming" | "ready" | "denied";
}

export interface OdiUnlock {
  key: number;
  docId: number;
  fragment: number;
  code: string;
}

export interface OdiState {
  session: OdiSession | null;
  items: OdiItem[];
  listLoading: boolean;
  docs: Record<number, OdiDoc>;
  unlocks: OdiUnlock[];
  event: OdiEvent | null;
}

const EVENT_STATUSES: OdiEventStatus[] = ["announce", "running", "won", "expired", "cancelled"];

const EMPTY_DOC = (id: number): OdiDoc => ({
  id,
  code: "",
  title: "",
  classification: "",
  reliability: 0,
  access: "locked",
  fragTotal: 0,
  body: "",
  fragments: [],
  status: "loading",
});

let state: OdiState = {
  session: null,
  items: [],
  listLoading: false,
  docs: {},
  unlocks: [],
  event: null,
};

const listeners = new Set<() => void>();
let pendingItems: OdiItem[] = [];
let unlockSeq = 0;
let eventSeq = 0;
let demoMode = false;
let demoResolver: ((id: number) => void) | null = null;

function setState(next: Partial<OdiState>) {
  state = { ...state, ...next };
  listeners.forEach((l) => l());
}

function patchDoc(id: number, patch: (doc: OdiDoc) => OdiDoc) {
  const prev = state.docs[id] ?? EMPTY_DOC(id);
  setState({ docs: { ...state.docs, [id]: patch(prev) } });
}

const str = (v: unknown) => (v == null ? "" : String(v));
const num = (v: unknown) => {
  const n = Number.parseInt(str(v), 10);
  return Number.isFinite(n) ? n : 0;
};

function asGroup(v: unknown): OdiGroup {
  const s = str(v);
  return s === "lore" || s === "intel" || s === "signal" ? s : "archive";
}

function asAccess(v: unknown): OdiAccess {
  const s = str(v);
  return s === "full" || s === "partial" ? s : "locked";
}

export const odiHandlers = {
  open(...a: unknown[]) {
    pendingItems = [];
    setState({
      session: {
        operator: str(a[0]),
        clanTag: str(a[1]),
        accountId: str(a[2]),
        seasonLabel: str(a[3]),
        chapterLabel: str(a[4]),
        seasonActive: str(a[5]) === "1",
        openedAt: Date.now(),
      },
      docs: {},
      unlocks: [],
    });
  },
  close() {
    pendingItems = [];
    setState({ session: null, docs: {}, unlocks: [], listLoading: false, event: null });
  },
  event(...a: unknown[]) {
    const status = str(a[2]) as OdiEventStatus;
    if (!EVENT_STATUSES.includes(status)) {
      setState({ event: null });
      return;
    }
    setState({
      event: {
        key: ++eventSeq,
        type: str(a[0]),
        title: str(a[1]),
        status,
        endsAt: Date.now() + num(a[3]) * 1000,
        detail: str(a[4]),
      },
    });
  },
  listBegin() {
    pendingItems = [];
    setState({ listLoading: true });
  },
  item(...a: unknown[]) {
    pendingItems.push({
      id: num(a[0]),
      group: asGroup(a[1]),
      code: str(a[2]),
      title: str(a[3]),
      classification: str(a[4]),
      reliability: Math.max(0, Math.min(100, num(a[5]))),
      access: asAccess(a[6]),
      seen: str(a[7]) === "1",
      seasonName: str(a[8]),
      exclusive: str(a[9]),
    });
  },
  listEnd() {
    const items = pendingItems;
    pendingItems = [];
    setState({ items, listLoading: false });
  },
  doc(...a: unknown[]) {
    const id = num(a[0]);
    patchDoc(id, () => ({
      ...EMPTY_DOC(id),
      code: str(a[1]),
      title: str(a[2]),
      classification: str(a[3]),
      reliability: Math.max(0, Math.min(100, num(a[4]))),
      access: asAccess(a[5]),
      fragTotal: num(a[6]),
      status: "streaming",
    }));
    setState({
      items: state.items.map((it) => (it.id === id ? { ...it, seen: true } : it)),
    });
  },
  chunk(...a: unknown[]) {
    const id = num(a[0]);
    const order = num(a[1]);
    const text = str(a[2]);
    patchDoc(id, (doc) => {
      if (order === 0) return { ...doc, body: doc.body + text };
      return {
        ...doc,
        fragments: doc.fragments.map((f) => (f.order === order ? { ...f, text: f.text + text } : f)),
      };
    });
  },
  frag(...a: unknown[]) {
    const id = num(a[0]);
    const fragment: OdiFragment = {
      order: num(a[1]),
      unlocked: str(a[3]) === "1",
      title: str(a[4]),
      image: str(a[5]),
      text: "",
    };
    patchDoc(id, (doc) => ({
      ...doc,
      fragTotal: num(a[2]) || doc.fragTotal,
      fragments: [...doc.fragments.filter((f) => f.order !== fragment.order), fragment].sort(
        (x, y) => x.order - y.order
      ),
    }));
  },
  docEnd(...a: unknown[]) {
    patchDoc(num(a[0]), (doc) => ({ ...doc, status: "ready" }));
  },
  denied(...a: unknown[]) {
    patchDoc(num(a[0]), (doc) => ({ ...doc, status: "denied" }));
  },
  unlock(...a: unknown[]) {
    const docId = num(a[0]);
    const entry: OdiUnlock = { key: ++unlockSeq, docId, fragment: num(a[1]), code: str(a[2]) };
    const docs = { ...state.docs };
    delete docs[docId];
    setState({ unlocks: [...state.unlocks, entry].slice(-4), docs });
  },
};

const BINDINGS: Array<[string, (...a: unknown[]) => void]> = [
  ["odi:open", odiHandlers.open],
  ["odi:close", odiHandlers.close],
  ["odi:listbegin", odiHandlers.listBegin],
  ["odi:item", odiHandlers.item],
  ["odi:listend", odiHandlers.listEnd],
  ["odi:doc", odiHandlers.doc],
  ["odi:chunk", odiHandlers.chunk],
  ["odi:frag", odiHandlers.frag],
  ["odi:docend", odiHandlers.docEnd],
  ["odi:denied", odiHandlers.denied],
  ["odi:unlock", odiHandlers.unlock],
  ["odi:event", odiHandlers.event],
];

let bound = false;

export function bindOdiStore() {
  if (bound) return;
  bound = true;
  for (const [event, handler] of BINDINGS) cefOn(event, handler);
}

export function enableOdiDemo(resolver: (id: number) => void) {
  demoMode = true;
  demoResolver = resolver;
}

export function requestOdiDoc(id: number, force = false) {
  const cached = state.docs[id];
  if (!force && cached && cached.status !== "denied") return;
  patchDoc(id, () => EMPTY_DOC(id));
  if (demoMode && demoResolver) {
    const resolve = demoResolver;
    window.setTimeout(() => resolve(id), 350);
    return;
  }
  cefEmit("odi:request", String(id));
}

export function dismissOdiUnlock(key: number) {
  setState({ unlocks: state.unlocks.filter((u) => u.key !== key) });
}

export function dismissOdiEvent(key: number) {
  if (state.event?.key === key) setState({ event: null });
}

export function useOdiStore(): OdiState {
  return useSyncExternalStore(
    (cb) => {
      listeners.add(cb);
      return () => listeners.delete(cb);
    },
    () => state
  );
}
