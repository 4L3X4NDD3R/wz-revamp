import { memo, useEffect, useRef, useState } from "react";
import {
  StyleSheet,
  View,
  Text,
  TouchableOpacity,
  TextInput,
  ScrollView,
} from "react-native";
import { useSettings } from "../../states/settings";
import { sc } from "../../utils/sizeScaler";
import { ClientFileStatus } from "../../utils/warzoneInstall";
import { getServerReachability, ServerReachability } from "./helpers";
import { WZ } from "./theme";

interface SidebarHomePanelProps {
  serverStatus: {
    online: boolean;
    players: number;
    maxPlayers: number;
    queryError?: boolean;
  };
  serverAddress?: string;
  playerName: string;
  ping?: number | null;
  gtaPath?: string;
  clientStatus?: ClientFileStatus;
  onOpenInstall?: () => void;
  onVerify?: () => void;
  verifying?: boolean;
}

const serverState: Record<ServerReachability, { label: string; color: string }> = {
  online: { label: "En línea", color: WZ.ok },
  unreachable: { label: "Sin respuesta", color: WZ.amber },
  offline: { label: "Fuera de línea", color: WZ.red },
};

const gameState = (status?: ClientFileStatus) => {
  switch (status) {
    case "ready":
      return { label: "Listo", color: WZ.ok };
    case "syncing":
    case "checking":
      return { label: "Verificando", color: WZ.amber };
    case "error":
      return { label: "Con errores", color: WZ.red };
    case "missing_gta":
      return { label: "Sin instalar", color: WZ.red };
    default:
      return { label: "Pendiente", color: WZ.muted };
  }
};

const State = ({ label, color }: { label: string; color: string }) => (
  <View style={styles.state}>
    <View style={[styles.stateMark, { backgroundColor: color }]} />
    <Text style={[styles.stateText, { color }]}>{label}</Text>
  </View>
);

const SidebarHomePanel = memo(
  ({
    serverStatus,
    serverAddress,
    playerName,
    ping,
    gtaPath,
    clientStatus,
    onOpenInstall,
    onVerify,
    verifying,
  }: SidebarHomePanelProps) => {
    const { nickName, setNickName } = useSettings();
    const currentName = nickName || playerName || "Jugador";
    const [editing, setEditing] = useState(false);
    const [draft, setDraft] = useState(currentName);
    const inputRef = useRef<any>(null);

    useEffect(() => {
      if (!editing) setDraft(currentName);
    }, [currentName, editing]);

    useEffect(() => {
      if (editing) {
        setTimeout(() => {
          inputRef.current?.focus();
          inputRef.current?.select?.();
        }, 50);
      }
    }, [editing]);

    const commitName = () => {
      const trimmed = draft.trim();
      if (trimmed) setNickName(trimmed);
      else setDraft(currentName);
      setEditing(false);
    };

    const reachability = getServerReachability(
      serverStatus.online,
      !!serverStatus.queryError
    );
    const online = reachability === "online";

    return (
      <ScrollView
        style={styles.scroll}
        showsVerticalScrollIndicator={false}
        nestedScrollEnabled
      >
        <View style={styles.section}>
          <Text style={styles.key}>Servidor</Text>
          <State {...serverState[reachability]} />
          <View style={styles.big}>
            <Text style={styles.bigNumber}>
              {online ? serverStatus.players : "—"}
            </Text>
            <Text style={styles.bigUnit}>
              / {serverStatus.maxPlayers || "—"} jugadores
            </Text>
          </View>
          <View style={styles.meta}>
            <Text style={styles.metaKey}>Ping</Text>
            <Text style={styles.metaValue}>
              {ping != null && online ? `${ping} ms` : "—"}
            </Text>
          </View>
          {serverAddress ? (
            <View style={styles.meta}>
              <Text style={styles.metaKey}>Dirección</Text>
              <Text style={styles.metaValue} selectable>
                {serverAddress}
              </Text>
            </View>
          ) : null}
        </View>

        <View style={styles.section}>
          <Text style={styles.key}>Tu nombre</Text>
          <View style={styles.row}>
            {editing ? (
              <TextInput
                ref={inputRef}
                style={styles.nameInput}
                value={draft}
                onChangeText={setDraft}
                onBlur={commitName}
                onKeyPress={(e) => {
                  if (e.nativeEvent.key === "Enter") commitName();
                  if (e.nativeEvent.key === "Escape") {
                    setDraft(currentName);
                    setEditing(false);
                  }
                }}
                maxLength={24}
                // @ts-ignore
                outlineStyle="none"
              />
            ) : (
              <Text style={styles.name} numberOfLines={1}>
                {currentName}
              </Text>
            )}
            {!editing ? (
              <TouchableOpacity onPress={() => setEditing(true)}>
                <Text style={styles.action}>Cambiar</Text>
              </TouchableOpacity>
            ) : null}
          </View>
        </View>

        <View style={styles.section}>
          <Text style={styles.key}>Juego</Text>
          <View style={styles.row}>
            <State {...gameState(clientStatus)} />
            <TouchableOpacity onPress={onOpenInstall}>
              <Text style={styles.action}>Opciones</Text>
            </TouchableOpacity>
          </View>
          {gtaPath ? (
            <Text
              style={styles.path}
              numberOfLines={2}
              // @ts-ignore
              title={gtaPath}
            >
              {gtaPath.replace(/\//g, "\\")}
            </Text>
          ) : null}
          {onVerify ? (
            <TouchableOpacity
              style={[styles.verify, verifying && styles.verifyBusy]}
              onPress={onVerify}
              disabled={verifying}
              activeOpacity={0.8}
              // @ts-ignore
              title="Revisa los archivos que instala el launcher (SA-MP, CEF, mods) y vuelve a bajar los que estén rotos. No toca el GTA."
            >
              <Text style={styles.verifyText}>
                {verifying ? "Verificando…" : "Verificar archivos"}
              </Text>
            </TouchableOpacity>
          ) : null}
        </View>
      </ScrollView>
    );
  }
);

const styles = StyleSheet.create({
  scroll: {
    flex: 1,
    minHeight: 0,
  },
  section: {
    paddingHorizontal: sc(20),
    paddingVertical: sc(18),
    borderBottomWidth: 1,
    borderBottomColor: WZ.line,
  },
  key: {
    fontSize: sc(12),
    color: WZ.muted,
    marginBottom: sc(6),
  },
  state: {
    flexDirection: "row",
    alignItems: "center",
    gap: sc(7),
  },
  stateMark: {
    width: sc(7),
    height: sc(7),
  },
  stateText: {
    fontSize: sc(13),
    fontWeight: "600",
  },
  big: {
    flexDirection: "row",
    alignItems: "baseline",
    gap: sc(8),
    marginTop: sc(8),
    marginBottom: sc(10),
  },
  bigNumber: {
    // @ts-ignore
    fontFamily: WZ.display,
    fontSize: sc(40),
    lineHeight: sc(40),
    color: WZ.cream,
  },
  bigUnit: {
    fontSize: sc(13),
    color: WZ.creamDim,
  },
  meta: {
    flexDirection: "row",
    gap: sc(14),
    marginTop: sc(4),
  },
  metaKey: {
    width: sc(62),
    fontSize: sc(12),
    color: WZ.muted,
  },
  metaValue: {
    fontSize: sc(12),
    color: WZ.creamDim,
    // @ts-ignore
    fontVariantNumeric: "tabular-nums",
  },
  row: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    gap: sc(10),
  },
  name: {
    flex: 1,
    fontSize: sc(15),
    fontWeight: "600",
    color: WZ.cream,
  },
  nameInput: {
    flex: 1,
    fontSize: sc(15),
    fontWeight: "600",
    color: WZ.cream,
    padding: 0,
    borderBottomWidth: 1,
    borderBottomColor: WZ.oliveHi,
    // @ts-ignore
    outlineStyle: "none",
  },
  action: {
    fontSize: sc(12),
    color: WZ.creamDim,
    textDecorationLine: "underline",
  },
  path: {
    marginTop: sc(6),
    fontSize: sc(12),
    color: WZ.creamDim,
  },
  verify: {
    alignSelf: "flex-start",
    marginTop: sc(12),
    paddingVertical: sc(6),
    paddingHorizontal: sc(10),
    borderWidth: 1,
    borderColor: WZ.line,
  },
  verifyBusy: {
    opacity: 0.5,
  },
  verifyText: {
    fontSize: sc(12),
    fontWeight: "600",
    color: WZ.creamDim,
  },
});

SidebarHomePanel.displayName = "SidebarHomePanel";

export default SidebarHomePanel;
