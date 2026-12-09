import { useCallback } from "react";
import {
  StyleSheet,
  TouchableOpacity,
  View,
  useWindowDimensions,
} from "react-native";
import Icon from "../../components/Icon";
import StaticModal from "../../components/StaticModal";
import Text from "../../components/Text";
import { images } from "../../constants/images";
import { useAppState } from "../../states/app";
import { useSettingsModal } from "../../states/settingsModal";
import { useTheme } from "../../states/theme";
import { sc } from "../../utils/sizeScaler";
import WarzoneGeneral from "./Tab/WarzoneGeneral";

const MODAL_WIDTH = 480;
const MODAL_HEIGHT = 280;
const TITLEBAR_HEIGHT = 25;

const SettingsModal = () => {
  const { height, width } = useWindowDimensions();
  const { nativeAppVersion } = useAppState();
  const { theme } = useTheme();
  const { hide, visible } = useSettingsModal();

  const handleDismiss = useCallback(() => {
    hide();
  }, [hide]);

  if (!visible) {
    return null;
  }

  return (
    <StaticModal onDismiss={handleDismiss}>
      <View
        style={[
          styles.container,
          {
            top: height / 2 - MODAL_HEIGHT / 2 - TITLEBAR_HEIGHT,
            left: width / 2 - MODAL_WIDTH / 2,
            height: MODAL_HEIGHT,
            width: MODAL_WIDTH,
            backgroundColor: theme.secondary,
          },
        ]}
      >
        <Text semibold color={theme.textPrimary} size={3} style={styles.title}>
          Instalacion
        </Text>
        <WarzoneGeneral />
        <View style={styles.appInfoContainer}>
          <Text size={1} color={theme.textSecondary}>
            Warzone Launcher v{nativeAppVersion}
          </Text>
        </View>
        <TouchableOpacity style={styles.closeButton} onPress={handleDismiss}>
          <Icon
            image={images.icons.close}
            size={sc(20)}
            color={theme.textSecondary}
          />
        </TouchableOpacity>
      </View>
    </StaticModal>
  );
};

const styles = StyleSheet.create({
  container: {
    borderRadius: sc(11),
    position: "absolute",
    shadowColor: "#000",
    shadowOffset: { width: 0, height: 0 },
    shadowOpacity: 0.9,
    shadowRadius: 10,
  },
  title: {
    paddingHorizontal: sc(16),
    paddingTop: sc(16),
  },
  appInfoContainer: {
    height: 28,
    justifyContent: "center",
    width: "100%",
    alignItems: "center",
    paddingBottom: sc(8),
  },
  closeButton: {
    position: "absolute",
    top: sc(15),
    right: sc(15),
    height: sc(20),
    width: sc(20),
  },
});

export default SettingsModal;
