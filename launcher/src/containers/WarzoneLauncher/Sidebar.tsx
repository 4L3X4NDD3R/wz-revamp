import { memo, useState } from "react";
import { StyleSheet, View, Text, TouchableOpacity } from "react-native";
import { open } from "@tauri-apps/api/shell";
import Icon from "../../components/Icon";
import { images } from "../../constants/images";
import { useAppState } from "../../states/app";
import { useSettings } from "../../states/settings";
import { sc } from "../../utils/sizeScaler";
import { ClientFileStatus } from "../../utils/warzoneInstall";
import SidebarHomePanel from "./SidebarHomePanel";
import SidebarModsPanel from "./SidebarModsPanel";
import SidebarPlayersPanel from "./SidebarPlayersPanel";
import { WZ } from "./theme";
import { Player } from "../../utils/types";

type SidebarPage = "home" | "players" | "mods";

interface SidebarProps {
  serverStatus: {
    online: boolean;
    players: number;
    maxPlayers: number;
    playerList: Player[];
    queryError?: boolean;
  };
  serverAddress?: string;
  playerName: string;
  ping?: number | null;
  discordUrl?: string;
  facebookUrl?: string;
  gtaPath?: string;
  modsUrl?: string;
  clientStatus?: ClientFileStatus;
  onOpenInstall?: () => void;
  onVerify?: () => void;
  verifying?: boolean;
}

const Sidebar = memo(
  ({
    serverStatus,
    serverAddress,
    playerName,
    ping,
    discordUrl,
    facebookUrl,
    gtaPath,
    modsUrl,
    clientStatus,
    onOpenInstall,
    onVerify,
    verifying,
  }: SidebarProps) => {
    const { nickName } = useSettings();
    const { nativeAppVersion } = useAppState();
    const [page, setPage] = useState<SidebarPage>("home");
    const localName = nickName || playerName;

    const tab = (id: SidebarPage, label: string, count?: number) => (
      <TouchableOpacity
        key={id}
        style={[styles.tab, page === id && styles.tabActive]}
        onPress={() => setPage(id)}
        activeOpacity={0.85}
      >
        <Text style={[styles.tabText, page === id && styles.tabTextActive]}>
          {label}
          {count !== undefined ? (
            <Text style={styles.tabCount}> {count}</Text>
          ) : null}
        </Text>
      </TouchableOpacity>
    );

    return (
      <View style={styles.sidebar}>
        <View style={styles.tabs}>
          {tab("home", "Inicio")}
          {tab("players", "Jugadores", serverStatus.players)}
          {tab("mods", "Mods")}
        </View>

        <View style={styles.pageBody}>
          {page === "home" ? (
            <SidebarHomePanel
              serverStatus={serverStatus}
              serverAddress={serverAddress}
              playerName={playerName}
              ping={ping}
              gtaPath={gtaPath}
              clientStatus={clientStatus}
              onOpenInstall={onOpenInstall}
              onVerify={onVerify}
              verifying={verifying}
            />
          ) : page === "players" ? (
            <View style={styles.padded}>
              <SidebarPlayersPanel
                online={serverStatus.online}
                queryError={serverStatus.queryError}
                players={serverStatus.players}
                maxPlayers={serverStatus.maxPlayers}
                playerList={serverStatus.playerList}
                localPlayerName={localName}
              />
            </View>
          ) : (
            <View style={styles.padded}>
              <SidebarModsPanel
                modsUrl={modsUrl}
                gtaPath={gtaPath}
                gtaReady={
                  Boolean(gtaPath) &&
                  clientStatus !== "missing_gta" &&
                  clientStatus !== "unknown"
                }
              />
            </View>
          )}
        </View>

        <View style={styles.footer}>
          <View style={styles.footerLinks}>
            {discordUrl ? (
              <TouchableOpacity
                style={styles.footerLink}
                onPress={() => open(discordUrl)}
              >
                <Icon
                  image={`/${images.icons.discord}`}
                  size={sc(14)}
                  color={WZ.creamDim}
                  svg
                />
                <Text style={styles.footerLinkText}>Discord</Text>
              </TouchableOpacity>
            ) : null}
            {facebookUrl ? (
              <TouchableOpacity
                style={styles.footerLink}
                onPress={() => open(facebookUrl)}
              >
                <Text style={styles.footerLinkText}>Facebook</Text>
              </TouchableOpacity>
            ) : null}
          </View>
          {nativeAppVersion ? (
            <Text style={styles.version}>v{nativeAppVersion}</Text>
          ) : null}
        </View>
      </View>
    );
  }
);

const styles = StyleSheet.create({
  sidebar: {
    width: sc(268),
    height: "100%",
    flexShrink: 0,
    backgroundColor: WZ.ink2,
    borderRightWidth: 1,
    borderRightColor: WZ.line,
  },
  tabs: {
    flexDirection: "row",
    gap: sc(20),
    paddingHorizontal: sc(20),
    borderBottomWidth: 1,
    borderBottomColor: WZ.line,
  },
  tab: {
    paddingTop: sc(14),
    paddingBottom: sc(12),
    borderBottomWidth: 2,
    borderBottomColor: "transparent",
    marginBottom: -1,
  },
  tabActive: {
    borderBottomColor: WZ.cream,
  },
  tabText: {
    fontSize: sc(13),
    fontWeight: "600",
    color: WZ.muted,
  },
  tabTextActive: {
    color: WZ.cream,
  },
  tabCount: {
    fontWeight: "400",
    color: WZ.muted,
  },
  pageBody: {
    flex: 1,
    minHeight: 0,
    overflow: "hidden",
  },
  padded: {
    flex: 1,
    minHeight: 0,
    paddingHorizontal: sc(16),
    paddingVertical: sc(14),
  },
  footer: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    paddingHorizontal: sc(20),
    paddingVertical: sc(14),
    borderTopWidth: 1,
    borderTopColor: WZ.line,
  },
  footerLinks: {
    flexDirection: "row",
    gap: sc(16),
  },
  footerLink: {
    flexDirection: "row",
    alignItems: "center",
    gap: sc(6),
  },
  footerLinkText: {
    fontSize: sc(12),
    color: WZ.creamDim,
  },
  version: {
    fontSize: sc(12),
    color: WZ.muted,
  },
});

Sidebar.displayName = "Sidebar";

export default Sidebar;
