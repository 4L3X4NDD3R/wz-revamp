import { memo, useEffect, useState } from "react";
import {
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
  useWindowDimensions,
} from "react-native";
import StaticModal from "../../components/StaticModal";
import { sc } from "../../utils/sizeScaler";
import { isDefaultPlayerName } from "./helpers";
import { WZ } from "./theme";

interface NicknamePromptProps {
  visible: boolean;
  initialName: string;
  onSave: (name: string) => void;
  onDismiss: () => void;
}

function nicknameError(value: string): string {
  const trimmed = value.trim();
  if (!trimmed) return "Escribe un nombre.";
  if (trimmed.length < 3) return "Usa al menos 3 caracteres.";
  if (trimmed.length > 24) return "Maximo 24 caracteres.";
  if (/\s/.test(trimmed)) return "El nombre no puede tener espacios.";
  if (isDefaultPlayerName(trimmed)) return "Elige un nombre distinto de Jugador.";
  return "";
}

const NicknamePrompt = memo(
  ({ visible, initialName, onSave, onDismiss }: NicknamePromptProps) => {
    const { height, width } = useWindowDimensions();
    const [value, setValue] = useState(initialName);
    const [error, setError] = useState("");

    useEffect(() => {
      if (!visible) return;
      const start = isDefaultPlayerName(initialName) ? "" : initialName;
      setValue(start);
      setError("");
    }, [visible, initialName]);

    if (!visible) return null;

    const submit = () => {
      const message = nicknameError(value);
      if (message) {
        setError(message);
        return;
      }
      onSave(value.trim());
    };

    const boxWidth = Math.min(360, width - 48);

    return (
      <StaticModal onDismiss={onDismiss}>
        <View
          style={[
            styles.card,
            {
              width: boxWidth,
              top: height / 2 - 120,
              left: (width - boxWidth) / 2,
            },
          ]}
        >
          <Text style={styles.title}>Cambia tu nombre</Text>
          <Text style={styles.body}>
            Estas usando el nombre por defecto. Elige otro para entrar al servidor.
          </Text>
          <TextInput
            style={styles.input}
            value={value}
            onChangeText={(text) => {
              setValue(text);
              if (error) setError("");
            }}
            placeholder="Tu nombre"
            placeholderTextColor={WZ.textLabel}
            maxLength={24}
            autoFocus
            onSubmitEditing={submit}
            // @ts-ignore
            outlineStyle="none"
          />
          {error ? <Text style={styles.error}>{error}</Text> : null}
          <View style={styles.actions}>
            <TouchableOpacity style={styles.secondary} onPress={onDismiss}>
              <Text style={styles.secondaryText}>Ahora no</Text>
            </TouchableOpacity>
            <TouchableOpacity style={styles.primary} onPress={submit}>
              <Text style={styles.primaryText}>Guardar</Text>
            </TouchableOpacity>
          </View>
        </View>
      </StaticModal>
    );
  }
);

const styles = StyleSheet.create({
  card: {
    position: "absolute",
    backgroundColor: WZ.panel,
    borderRadius: sc(12),
    borderWidth: 1,
    borderColor: WZ.panelBorder,
    padding: sc(18),
    zIndex: 2,
  },
  title: {
    color: WZ.text,
    fontSize: sc(16),
    fontWeight: "800",
    marginBottom: sc(8),
  },
  body: {
    color: WZ.textMuted,
    fontSize: sc(13),
    lineHeight: sc(18),
    marginBottom: sc(14),
  },
  input: {
    backgroundColor: "rgba(0,0,0,0.28)",
    borderWidth: 1,
    borderColor: WZ.panelBorder,
    borderRadius: sc(8),
    color: WZ.text,
    fontSize: sc(14),
    fontWeight: "600",
    paddingHorizontal: sc(12),
    paddingVertical: sc(10),
    // @ts-ignore
    outlineStyle: "none",
  },
  error: {
    color: WZ.offline,
    fontSize: sc(11),
    marginTop: sc(6),
  },
  actions: {
    flexDirection: "row",
    justifyContent: "flex-end",
    gap: sc(8),
    marginTop: sc(16),
  },
  secondary: {
    paddingHorizontal: sc(12),
    paddingVertical: sc(8),
    borderRadius: sc(8),
  },
  secondaryText: {
    color: WZ.textMuted,
    fontSize: sc(13),
    fontWeight: "600",
  },
  primary: {
    backgroundColor: WZ.accent,
    paddingHorizontal: sc(14),
    paddingVertical: sc(8),
    borderRadius: sc(8),
  },
  primaryText: {
    color: WZ.text,
    fontSize: sc(13),
    fontWeight: "700",
  },
});

NicknamePrompt.displayName = "NicknamePrompt";

export default NicknamePrompt;
