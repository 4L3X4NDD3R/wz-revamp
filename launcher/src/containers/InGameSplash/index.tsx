import { CSSProperties, memo } from "react";
import { StyleSheet, View } from "react-native";
import { images } from "../../constants/images";

const bannerStyle: CSSProperties = {
  width: "100%",
  height: "100%",
  objectFit: "cover",
  display: "block",
  userSelect: "none",
  pointerEvents: "none",
};

const InGameSplash = memo(() => {
  return (
    <View style={styles.root}>
      <img
        src={`/${images.warzoneSplash}`}
        alt="Warzone"
        style={bannerStyle}
      />
    </View>
  );
});

InGameSplash.displayName = "InGameSplash";

const styles = StyleSheet.create({
  root: {
    // @ts-ignore
    width: "100vw",
    // @ts-ignore
    height: "100vh",
    backgroundColor: "#000",
    overflow: "hidden",
  },
});

export default InGameSplash;
