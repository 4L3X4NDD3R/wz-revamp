import { useCallback, useEffect, useState } from "react";
import { StyleSheet, TextInput, TouchableOpacity, View } from "react-native";
import Text from "../../../components/Text";
import { useTheme } from "../../../states/theme";
import {
  LauncherConfig,
  loadLauncherConfig,
  saveLauncherConfig,
} from "../../../utils/launcherConfig";
import { sc } from "../../../utils/sizeScaler";

const Server = () => {
  const { theme } = useTheme();
  const [ip, setIp] = useState("");
  const [port, setPort] = useState("7777");
  const [name, setName] = useState("");
  const [saving, setSaving] = useState(false);
  const [saved, setSaved] = useState(false);

  useEffect(() => {
    loadLauncherConfig()
      .then((config) => {
        setIp(config.server.ip);
        setPort(String(config.server.port));
        setName(config.server.name);
      })
      .catch(() => {});
  }, []);

  const handleSave = useCallback(async () => {
    setSaving(true);
    setSaved(false);
    try {
      const config = await loadLauncherConfig();
      const parsedPort = parseInt(port, 10);
      if (!ip.trim() || isNaN(parsedPort) || parsedPort <= 0) {
        return;
      }

      const updated: LauncherConfig = {
        ...config,
        server: {
          ip: ip.trim(),
          port: parsedPort,
          name: name.trim() || config.server.name,
        },
      };

      await saveLauncherConfig(updated);
      setSaved(true);
      setTimeout(() => setSaved(false), 2000);
    } finally {
      setSaving(false);
    }
  }, [ip, port, name]);

  return (
    <View style={styles.container}>
      <Text semibold color={theme.textPrimary} size={2}>
        Server IP:
      </Text>
      <TextInput
        value={ip}
        onChangeText={setIp}
        style={[
          styles.input,
          {
            color: theme.textPrimary,
            backgroundColor: theme.textInputBackgroundColor,
          },
        ]}
        placeholder="127.0.0.1"
        placeholderTextColor={theme.textSecondary}
      />

      <Text semibold color={theme.textPrimary} size={2} style={styles.label}>
        Port:
      </Text>
      <TextInput
        value={port}
        onChangeText={setPort}
        style={[
          styles.input,
          {
            color: theme.textPrimary,
            backgroundColor: theme.textInputBackgroundColor,
          },
        ]}
        keyboardType="numeric"
        placeholder="7777"
        placeholderTextColor={theme.textSecondary}
      />

      <Text semibold color={theme.textPrimary} size={2} style={styles.label}>
        Server name:
      </Text>
      <TextInput
        value={name}
        onChangeText={setName}
        style={[
          styles.input,
          {
            color: theme.textPrimary,
            backgroundColor: theme.textInputBackgroundColor,
          },
        ]}
        placeholder="WARZONE 2026"
        placeholderTextColor={theme.textSecondary}
      />

      <TouchableOpacity
        style={[styles.saveButton, { backgroundColor: `${theme.primary}BB` }]}
        onPress={handleSave}
        disabled={saving}
      >
        <Text semibold color="#FFFFFF" size={2}>
          {saving ? "Saving..." : saved ? "Saved" : "Save server config"}
        </Text>
      </TouchableOpacity>
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    paddingHorizontal: 12,
    paddingVertical: 10,
    flex: 1,
  },
  label: {
    marginTop: sc(8),
  },
  input: {
    paddingHorizontal: sc(10),
    height: sc(36),
    borderRadius: sc(5),
    marginTop: sc(4),
    fontFamily: "Proxima Nova Regular",
    fontSize: sc(15),
    // @ts-ignore
    outlineStyle: "none",
  },
  saveButton: {
    marginTop: sc(12),
    height: sc(36),
    borderRadius: sc(5),
    justifyContent: "center",
    alignItems: "center",
  },
});

export default Server;
