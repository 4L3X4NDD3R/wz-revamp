import { memo, useMemo } from "react";
import { StyleSheet, View, Text, ScrollView } from "react-native";
import { sc } from "../../utils/sizeScaler";
import { Player } from "../../utils/types";
import { getServerReachability } from "./helpers";
import { WZ } from "./theme";

const ROW_HEIGHT = sc(26);

interface SidebarPlayersPanelProps {
  online: boolean;
  queryError?: boolean;
  players: number;
  maxPlayers: number;
  playerList: Player[];
  localPlayerName?: string;
}

const SidebarPlayersPanel = memo(
  ({
    online,
    queryError,
    players,
    maxPlayers,
    playerList,
    localPlayerName,
  }: SidebarPlayersPanelProps) => {
    const reachability = getServerReachability(online, !!queryError);
    const normalizedLocal = localPlayerName?.trim().toLowerCase();

    const sortedPlayers = useMemo(() => {
      if (!normalizedLocal) return playerList;
      return [...playerList].sort((a, b) => {
        const aYou = a.name.trim().toLowerCase() === normalizedLocal;
        const bYou = b.name.trim().toLowerCase() === normalizedLocal;
        if (aYou && !bYou) return -1;
        if (!aYou && bYou) return 1;
        return a.name.localeCompare(b.name);
      });
    }, [playerList, normalizedLocal]);

    return (
      <View style={styles.panel}>
        <View style={styles.summaryRow}>
          <Text style={styles.summaryTitle}>Conectados</Text>
          <Text style={styles.summaryCount}>
            {players} / {maxPlayers}
          </Text>
        </View>

        {reachability !== "online" ? (
          <View style={styles.emptyWrap}>
            <Text style={styles.emptyText}>Servidor fuera de linea</Text>
          </View>
        ) : sortedPlayers.length === 0 ? (
          <View style={styles.emptyWrap}>
            <Text style={styles.emptyText}>
              {players > 0 ? "Cargando lista..." : "Nadie conectado"}
            </Text>
          </View>
        ) : (
          <View style={styles.listWrap}>
            <View style={styles.tableHeader}>
              <Text style={[styles.colHead, styles.colIdx]}>#</Text>
              <Text style={[styles.colHead, styles.colName]}>Nombre</Text>
              <Text style={[styles.colHead, styles.colScore]}>Score</Text>
            </View>
            <ScrollView
              testID="warzone-players-list"
              style={styles.listScroll}
              contentContainerStyle={styles.listScrollContent}
              showsVerticalScrollIndicator
              nestedScrollEnabled
            >
              {sortedPlayers.map((player, index) => {
                const isYou =
                  normalizedLocal &&
                  player.name.trim().toLowerCase() === normalizedLocal;
                return (
                  <View
                    key={`${player.name}-${index}`}
                    style={[
                      styles.playerRow,
                      index % 2 === 1 ? styles.playerRowAlt : undefined,
                      isYou ? styles.playerRowYou : undefined,
                    ]}
                  >
                    <Text style={[styles.colIdx, styles.colIdxData]}>
                      {index + 1}
                    </Text>
                    <Text
                      style={[
                        styles.colName,
                        styles.playerName,
                        isYou ? styles.playerNameYou : undefined,
                      ]}
                      numberOfLines={1}
                      // @ts-ignore
                      title={player.name}
                    >
                      {player.name}
                    </Text>
                    <Text style={[styles.colScore, styles.playerScore]}>
                      {player.score}
                    </Text>
                  </View>
                );
              })}
            </ScrollView>
          </View>
        )}
      </View>
    );
  }
);

const styles = StyleSheet.create({
  panel: {
    flex: 1,
    minHeight: 0,
  },
  summaryRow: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    marginBottom: sc(10),
    paddingBottom: sc(8),
    borderBottomWidth: 1,
    borderBottomColor: WZ.panelBorder,
  },
  summaryTitle: {
    fontSize: sc(11),
    fontWeight: "700",
    color: WZ.textLabel,
    letterSpacing: sc(0.8),
    textTransform: "uppercase",
  },
  summaryCount: {
    fontSize: sc(12),
    fontWeight: "800",
    color: WZ.accentLight,
  },
  emptyWrap: {
    flex: 1,
    justifyContent: "center",
    alignItems: "center",
    paddingVertical: sc(24),
  },
  emptyText: {
    fontSize: sc(12),
    color: WZ.textMuted,
    fontStyle: "italic",
    textAlign: "center",
  },
  listWrap: {
    flex: 1,
    minHeight: 0,
    backgroundColor: WZ.panel,
    borderRadius: sc(10),
    borderWidth: 1,
    borderColor: WZ.panelBorder,
    overflow: "hidden",
  },
  tableHeader: {
    flexDirection: "row",
    alignItems: "center",
    paddingHorizontal: sc(10),
    paddingVertical: sc(8),
    borderBottomWidth: 1,
    borderBottomColor: WZ.panelBorder,
    backgroundColor: "rgba(0,0,0,0.25)",
  },
  colHead: {
    fontSize: sc(9),
    fontWeight: "700",
    color: WZ.textLabel,
    letterSpacing: sc(0.5),
    textTransform: "uppercase",
  },
  listScroll: {
    flex: 1,
    minHeight: 0,
  },
  listScrollContent: {
    paddingVertical: sc(4),
    paddingBottom: sc(12),
  },
  playerRow: {
    flexDirection: "row",
    alignItems: "center",
    height: ROW_HEIGHT,
    paddingHorizontal: sc(10),
  },
  playerRowAlt: {
    backgroundColor: "rgba(0,0,0,0.18)",
  },
  playerRowYou: {
    backgroundColor: "rgba(85, 107, 47, 0.45)",
  },
  colIdx: {
    width: sc(24),
    fontSize: sc(9),
    fontWeight: "700",
    color: WZ.textLabel,
  },
  colIdxData: {
    color: WZ.textMuted,
    fontWeight: "600",
  },
  colName: {
    flex: 1,
    marginRight: sc(8),
  },
  playerName: {
    fontSize: sc(12),
    fontWeight: "500",
    color: WZ.text,
  },
  playerNameYou: {
    fontWeight: "700",
    color: WZ.accentLight,
  },
  colScore: {
    width: sc(40),
    textAlign: "right",
  },
  playerScore: {
    fontSize: sc(11),
    fontWeight: "600",
    color: WZ.textMuted,
  },
});

SidebarPlayersPanel.displayName = "SidebarPlayersPanel";

export default SidebarPlayersPanel;
