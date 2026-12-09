import { memo, useCallback, useEffect, useState } from "react";
import { StyleSheet, View, Text, TouchableOpacity, ScrollView } from "react-native";
import { invoke } from "@tauri-apps/api";
import { sc } from "../../utils/sizeScaler";
import { WZ } from "./theme";

interface SuggestedFile {
  path: string;
  hash: string;
}

interface SuggestedMod {
  id: string;
  name: string;
  description: string;
  files: SuggestedFile[];
  installed: boolean;
}

interface SidebarModsPanelProps {
  modsUrl?: string;
  gtaPath?: string;
  gtaReady?: boolean;
}

const SidebarModsPanel = memo(({ modsUrl, gtaPath, gtaReady }: SidebarModsPanelProps) => {
  const [mods, setMods] = useState<SuggestedMod[]>([]);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [note, setNote] = useState("");

  const loadMods = useCallback(async () => {
    if (!modsUrl) {
      setMods([]);
      setNote("Falta la URL de mods.");
      return;
    }
    try {
      const listed = await invoke<SuggestedMod[]>("list_suggested_mods", {
        modsUrl,
        gtaPath: gtaPath || "",
      });
      setMods(listed);
      if (!gtaReady) {
        setNote("Descarga el juego primero.");
      } else {
        setNote(listed.length === 0 ? "No hay mods sugeridos." : "");
      }
    } catch (error) {
      setNote(String(error));
    }
  }, [gtaPath, gtaReady, modsUrl]);

  useEffect(() => {
    loadMods();
  }, [loadMods]);

  const toggle = async (mod: SuggestedMod) => {
    if (!gtaReady || !gtaPath) {
      setNote("Descarga el juego primero.");
      return;
    }
    if (!modsUrl) return;
    setBusyId(mod.id);
    setNote("");
    try {
      const files = mod.files.map((file) => file.path);
      if (mod.installed) {
        await invoke("remove_suggested_files", { files, gtaPath });
      } else {
        await invoke("install_suggested_mod", { modsUrl, files, gtaPath });
      }
      await loadMods();
    } catch (error) {
      setNote(String(error));
    } finally {
      setBusyId(null);
    }
  };

  return (
    <View style={styles.panel}>
      <Text style={styles.sectionLabel}>SUGERIDOS</Text>
      <ScrollView
        style={styles.list}
        contentContainerStyle={styles.listContent}
        showsVerticalScrollIndicator={false}
      >
        {mods.map((mod) => {
          const busy = busyId === mod.id;
          return (
            <View key={mod.id} style={styles.card}>
              <Text style={styles.name} numberOfLines={1}>
                {mod.name}
              </Text>
              <Text style={styles.description}>{mod.description}</Text>
              <View style={styles.row}>
                <Text
                  style={[
                    styles.status,
                    { color: mod.installed ? WZ.online : WZ.textMuted },
                  ]}
                >
                  {mod.installed ? "INSTALADO" : "NO INSTALADO"}
                </Text>
                <TouchableOpacity
                  style={[
                    styles.button,
                    mod.installed && styles.buttonQuiet,
                    !gtaReady && styles.buttonDisabled,
                  ]}
                  activeOpacity={0.85}
                  disabled={!gtaReady || busy || busyId !== null}
                  onPress={() => toggle(mod)}
                >
                  <Text style={styles.buttonText}>
                    {busy ? "..." : mod.installed ? "QUITAR" : "INSTALAR"}
                  </Text>
                </TouchableOpacity>
              </View>
            </View>
          );
        })}
        {note ? <Text style={styles.note}>{note}</Text> : null}
      </ScrollView>
    </View>
  );
});

const styles = StyleSheet.create({
  panel: {
    flex: 1,
    minHeight: 0,
  },
  sectionLabel: {
    fontSize: sc(10),
    fontWeight: "700",
    color: WZ.textLabel,
    letterSpacing: sc(1.2),
    marginBottom: sc(10),
  },
  list: {
    flex: 1,
    minHeight: 0,
  },
  listContent: {
    paddingBottom: sc(8),
  },
  card: {
    backgroundColor: WZ.panel,
    borderRadius: sc(10),
    padding: sc(12),
    borderWidth: 1,
    borderColor: WZ.panelBorder,
    marginBottom: sc(8),
  },
  name: {
    fontSize: sc(13),
    fontWeight: "700",
    color: WZ.text,
  },
  description: {
    fontSize: sc(11),
    lineHeight: sc(15),
    color: WZ.textMuted,
    marginTop: sc(4),
  },
  row: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    marginTop: sc(10),
    gap: sc(8),
  },
  status: {
    fontSize: sc(10),
    fontWeight: "700",
    letterSpacing: sc(0.6),
  },
  button: {
    backgroundColor: WZ.accentDark,
    borderRadius: sc(6),
    paddingVertical: sc(6),
    paddingHorizontal: sc(10),
  },
  buttonQuiet: {
    backgroundColor: "transparent",
    borderWidth: 1,
    borderColor: WZ.panelBorder,
  },
  buttonDisabled: {
    opacity: 0.35,
  },
  buttonText: {
    fontSize: sc(10),
    fontWeight: "800",
    color: WZ.text,
    letterSpacing: sc(0.4),
  },
  note: {
    fontSize: sc(10),
    lineHeight: sc(14),
    color: WZ.textLabel,
    marginTop: sc(4),
  },
});

SidebarModsPanel.displayName = "SidebarModsPanel";

export default SidebarModsPanel;