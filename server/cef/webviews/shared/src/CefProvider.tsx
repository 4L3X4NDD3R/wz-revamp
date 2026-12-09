import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import { cefEmit, cefOff, cefOn, cefReady } from "./cef";

type CefCallback = (...args: unknown[]) => void;

interface CefContextType {
  isReady: boolean;
  emit: (event: string, ...args: unknown[]) => void;
  on: (event: string, callback: CefCallback) => void;
  off: (event: string, callback: CefCallback) => void;
}

const CefContext = createContext<CefContextType | null>(null);

export function CefProvider({ children }: { children: ReactNode }) {
  const [isReady, setIsReady] = useState(() => cefReady());

  useEffect(() => {
    if (cefReady()) {
      setIsReady(true);
      return;
    }

    const timer = window.setInterval(() => {
      if (cefReady()) {
        setIsReady(true);
        window.clearInterval(timer);
      }
    }, 50);

    return () => window.clearInterval(timer);
  }, []);

  const emit = useCallback(
    (event: string, ...args: unknown[]) => {
      cefEmit(event, ...args);
    },
    []
  );

  const on = useCallback((event: string, callback: CefCallback) => {
    cefOn(event, callback);
  }, []);

  const off = useCallback((event: string, callback: CefCallback) => {
    cefOff(event, callback);
  }, []);

  const value = useMemo(
    () => ({ isReady, emit, on, off }),
    [isReady, emit, on, off]
  );

  return <CefContext.Provider value={value}>{children}</CefContext.Provider>;
}

export function useCef() {
  const ctx = useContext(CefContext);
  if (!ctx) throw new Error("useCef must be used within CefProvider");
  return ctx;
}
