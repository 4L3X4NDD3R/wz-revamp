"use client";

import { useCallback, useState } from "react";
import type { TopsData } from "@/lib/types";
import { Hero } from "./Hero";
import { PlayerSearchResult, type SearchState } from "./PlayerSearch";
import { SearchSection } from "./SearchSection";
import { SiteFooter } from "./SiteFooter";
import { SiteHeader } from "./SiteHeader";
import { StatusSection } from "./StatusSection";
import { TopsSection } from "./TopsSection";

export function Landing({ initialTops }: { initialTops?: TopsData }) {
  const [queryNick, setQueryNick] = useState<string | null>(null);
  const [searchState, setSearchState] = useState<SearchState>({ status: "idle" });

  const onSelectNick = useCallback((name: string) => {
    setQueryNick(name);
  }, []);

  const onQueryConsumed = useCallback(() => {
    setQueryNick(null);
  }, []);

  return (
    <>
      <SiteHeader />
      <main>
        <Hero />
        <SearchSection
          queryNick={queryNick}
          onQueryConsumed={onQueryConsumed}
          onSearchState={setSearchState}
        />
        <PlayerSearchResult state={searchState} />
        <StatusSection onSelectNick={onSelectNick} />
        <TopsSection initialData={initialTops} onSelectNick={onSelectNick} />
      </main>
      <SiteFooter />
    </>
  );
}
