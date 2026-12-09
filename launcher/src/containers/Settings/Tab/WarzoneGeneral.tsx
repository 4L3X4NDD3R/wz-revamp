import { invoke } from "@tauri-apps/api";
import { open } from "@tauri-apps/api/dialog";
import { StyleSheet, TextInput, TouchableOpacity, View } from "react-native";
import Text from "../../../components/Text";
import { useAppState } from "../../../states/app";
import { useSettings } from "../../../states/settings";
import { useTheme } from "../../../states/theme";
import { checkDirectoryValidity } from "../../../utils/game";
import { syncGtaPathToConfig } from "../../../utils/launcherConfig";
import { sc } from "../../../utils/sizeScaler";

const WarzoneGeneral = () => {
  const { hostOS } = useAppState();
  const { theme } = useTheme();
  const { gtasaPath, setGTASAPath } = useSettings();

  const selectPath = async () => {
    const selected: string = (await open({
      defaultPath:
        hostOS === "Windows_NT" ? gtasaPath.replace(/\//g, "\\") : gtasaPath,
      directory: true,
    })) as string;

    if (selected) {
      const newPath = selected.replace(/\\/g, "/");
      const isDirValid = await checkDirectoryValidity(newPath);
      if (isDirValid) {
        setGTASAPath(newPath);
        await syncGtaPathToConfig(newPath);
      }
    }
  };

  const importDataFromSAMP = async () => {
    try {
      const path: string = await invoke("get_gtasa_path_from_samp");
      if (path.length) {
        const newPath = path.replace(/\\/g, "/");
        const isDirValid = await checkDirectoryValidity(newPath);
        if (isDirValid) {
          setGTASAPath(newPath);
          await syncGtaPathToConfig(newPath);
        }
      }
    } catch {
      // ignore missing samp registry data
    }
  };

  return (
    <View style={styles.container}>
      <Text semibold color={theme.textSecondary} size={1} style={styles.hint}>
        Solo puedes configurar la instalacion de GTA. El servidor y el idioma
        estan fijados por el launcher.
      </Text>

      <Text semibold color={theme.textPrimary} size={2}>
        Ruta de GTA San Andreas:
      </Text>
      <View style={styles.pathInputContainer}>
        <TextInput
          value={gtasaPath}
          onChangeText={(text) => setGTASAPath(text)}
          style={[
            styles.pathInput,
            {
              color: theme.textPrimary,
              backgroundColor: theme.textInputBackgroundColor,
            },
          ]}
        />
        <TouchableOpacity
          style={[styles.browseButton, { backgroundColor: `${theme.primary}BB` }]}
          onPress={selectPath}
        >
          <Text semibold color="#FFFFFF" size={2}>
            Examinar
          </Text>
        </TouchableOpacity>
      </View>

      <TouchableOpacity
        style={[styles.importButton, { backgroundColor: `${theme.primary}BB` }]}
        onPress={importDataFromSAMP}
      >
        <Text semibold color="#FFFFFF" size={2}>
          Importar ruta desde SA-MP
        </Text>
      </TouchableOpacity>
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    paddingHorizontal: 16,
    paddingVertical: 12,
    flex: 1,
  },
  hint: {
    marginBottom: 14,
    lineHeight: 18,
  },
  pathInputContainer: {
    flexDirection: "row",
    alignItems: "center",
    width: "100%",
    marginTop: 8,
  },
  pathInput: {
    paddingHorizontal: sc(10),
    flex: 1,
    height: sc(38),
    borderRadius: sc(5),
    // @ts-ignore
    outlineStyle: "none",
    fontSize: sc(15),
  },
  browseButton: {
    height: sc(36),
    paddingHorizontal: sc(14),
    borderRadius: sc(5),
    marginLeft: sc(10),
    justifyContent: "center",
    alignItems: "center",
  },
  importButton: {
    marginTop: sc(12),
    height: sc(38),
    paddingHorizontal: sc(12),
    borderRadius: sc(5),
    justifyContent: "center",
    alignItems: "center",
  },
});

export default WarzoneGeneral;
