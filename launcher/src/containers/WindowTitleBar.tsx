import { invoke } from "@tauri-apps/api";
import { appWindow } from "@tauri-apps/api/window";
import { useTranslation } from "react-i18next";
import { memo, useCallback, useMemo } from "react";
import {
  ColorValue,
  Pressable,
  StyleSheet,
  TouchableOpacity,
  View,
} from "react-native";
import Icon from "../components/Icon";
import Text from "../components/Text";
import { IN_GAME, IN_GAME_PROCESS_ID } from "../constants/app";
import { images } from "../constants/images";
import { useTheme } from "../states/theme";
import { sc } from "../utils/sizeScaler";

interface NativeButtonProps {
  size?: number;
  iconSize?: number;
  image: string;
  title?: string;
  onPress: () => void;
}

const NativeWindowTitleBarButtons = memo<NativeButtonProps>(
  ({ size = sc(30), image, onPress, iconSize = 15, title = "" }) => {
    const { theme } = useTheme();

    const buttonStyle = useMemo(
      () => ({
        height: size,
        width: size,
        borderRadius: sc(3),
      }),
      [size]
    );

    const pressableStyle = useMemo(
      () => ({
        height: "100%",
        width: "100%",
        justifyContent: "center" as const,
        alignItems: "center" as const,
      }),
      []
    );

    return (
      <div className="titlebar-button" style={buttonStyle}>
        {/* @ts-ignore */}
        <Pressable style={pressableStyle} onPress={onPress}>
          <Icon
            title={title}
            image={image}
            size={iconSize}
            color={theme.textPrimary}
          />
        </Pressable>
      </div>
    );
  }
);

interface CustomButtonProps {
  size?: number;
  iconSize?: number;
  image: string;
  title?: string;
  onPress: () => void;
  marginRight?: number;
  className?: string;
  color?: ColorValue;
  backgroundColor?: string;
}

const CustomWindowTitleBarButtons = memo<CustomButtonProps>(
  ({
    size = sc(30),
    image,
    onPress,
    iconSize = sc(20),
    title = "",
    className,
    marginRight = 0,
    color,
    backgroundColor,
  }) => {
    const isSvg = useMemo(() => image.includes(".svg"), [image]);

    const containerStyle = useMemo(
      () => ({
        height: size,
        width: size,
        borderRadius: sc(3),
        marginRight,
        backgroundColor,
      }),
      [size, marginRight, backgroundColor]
    );

    const pressableStyle = useMemo(
      () => ({
        height: "100%",
        width: "100%",
        justifyContent: "center" as const,
        alignItems: "center" as const,
      }),
      []
    );

    return (
      <div className={className} style={containerStyle}>
        {/* @ts-ignore */}
        <Pressable style={pressableStyle} onPress={onPress}>
          <Icon
            svg={isSvg}
            title={title}
            image={image}
            size={iconSize}
            color={color}
          />
        </Pressable>
      </div>
    );
  }
);

const WindowTitleBar = memo(() => {
  const { t, i18n } = useTranslation();
  const { theme } = useTheme();

  const containerStyles = useMemo(
    () => ({
      main: {
        width: "100%",
        display: "flex",
        flexDirection: "row" as const,
        justifyContent: "space-between" as const,
        alignItems: "center" as const,
        paddingVertical: sc(4),
        paddingLeft: sc(12),
        paddingRight: sc(6),
        borderBottomWidth: 1,
        borderBottomColor: "#262c21",
        backgroundColor: "#0f120d",
      },
      leftSection: {
        flexDirection: "row" as const,
        alignItems: "center" as const,
        flex: 1,
      },
      logoContainer: styles.logoContainer,
      titleText: {
        marginLeft: sc(8),
        // @ts-ignore
        fontFamily: '"Bebas Neue", sans-serif',
        fontSize: sc(16),
        letterSpacing: sc(1.5),
        color: "#a9a593",
      },
      dragRegion: {
        position: "absolute" as const,
        top: 0,
        left: 0,
        height: sc(32),
        width: "100%",
        display: "flex",
        flexDirection: "row" as const,
        justifyContent: "space-between" as const,
        alignItems: "center" as const,
        padding: sc(15),
      },
      rightSection: {
        flexDirection: "row" as const,
        alignItems: "center" as const,
        height: "100%",
      },
      inputs: {
        height: "100%",
        flex: 1,
        flexDirection: "row",
        alignItems: "center",
        justifyContent: "flex-end",
        marginRight: sc(10),
      },
      reconnectButton: {
        height: sc(35),
        alignItems: "center",
        justifyContent: "center",
        paddingHorizontal: sc(20),
        borderRadius: sc(5),
        backgroundColor: theme.primary,
        // @ts-ignore
        filter: `drop-shadow(0 0 20px ${theme.primary}44)`,
      },
    }),
    [theme.itemBackgroundColor]
  );

  const handleReconnect = useCallback(() => {
    invoke("send_message_to_game", {
      id: IN_GAME_PROCESS_ID,
      message: "reconnect",
    });
  }, []);

  const handleMinimize = useCallback(() => {
    appWindow.minimize();
  }, []);

  const handleMaximize = useCallback(() => {
    appWindow.toggleMaximize();
  }, []);

  const handleClose = useCallback(() => {
    if (IN_GAME) {
      invoke("send_message_to_game", {
        id: IN_GAME_PROCESS_ID,
        message: "close_overlay",
      });
    }

    setTimeout(
      () => {
        appWindow.close();
      },
      IN_GAME ? 300 : 0
    );
  }, []);

  const buttonTitles = useMemo(() => {
    return {
      reconnect: t("reconnect"),
      minimize: t("minimize"),
      maximize: t("maximize"),
      close: t("close"),
    };
  }, [t, i18n.language]);

  return (
    // @ts-ignore
    <View style={containerStyles.main}>
      <View style={containerStyles.leftSection}>
        <View style={containerStyles.logoContainer}>
          <img
            src={`/${images.warzoneLogo}`}
            alt="Warzone Launcher"
            style={{
              width: sc(22),
              height: sc(22),
              objectFit: "contain",
              borderRadius: sc(4),
            }}
          />
        </View>
        <Text
          semibold
          size={3}
          color="#a9a593"
          style={containerStyles.titleText}
        >
          OG Warzone
        </Text>
      </View>
      {!IN_GAME && (
        <div data-tauri-drag-region style={containerStyles.dragRegion} />
      )}
      {/* @ts-ignore */}
      <View style={containerStyles.rightSection}>
        {IN_GAME && (
          // @ts-ignore
          <View style={containerStyles.inputs}>
            <TouchableOpacity
              onPress={handleReconnect}
              // @ts-ignore
              style={containerStyles.reconnectButton}
            >
              <Text style={{ fontSize: sc(18) }} color="white" semibold>
                {buttonTitles.reconnect}
              </Text>
            </TouchableOpacity>
          </View>
        )}
        {!IN_GAME && (
          <>
            <NativeWindowTitleBarButtons
              title={buttonTitles.minimize}
              image={images.icons.windowMinimize}
              onPress={handleMinimize}
            />
            <NativeWindowTitleBarButtons
              title={buttonTitles.maximize}
              image={images.icons.windowMaximize}
              onPress={handleMaximize}
            />
          </>
        )}
        <NativeWindowTitleBarButtons
          title={buttonTitles.close}
          image={images.icons.windowClose}
          onPress={handleClose}
        />
      </View>
    </View>
  );
});

const styles = StyleSheet.create({
  logoContainer: {
    height: sc(32),
    width: sc(32),
    alignItems: "center",
    justifyContent: "center",
    borderRadius: sc(5),
  },
});

NativeWindowTitleBarButtons.displayName = "NativeWindowTitleBarButtons";
CustomWindowTitleBarButtons.displayName = "CustomWindowTitleBarButtons";
WindowTitleBar.displayName = "WindowTitleBar";

export default WindowTitleBar;
