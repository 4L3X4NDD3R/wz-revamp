"use client";

import { useState } from "react";
import { getBannerPublicUrl } from "@/lib/banner-url";
import styles from "./CallingCardBanner.module.css";

type Ext = "gif" | "png" | "webp";

export function CallingCardBanner({
  bannerKey,
  alt,
}: {
  bannerKey: string;
  alt: string;
}) {
  const [ext, setExt] = useState<Ext>("gif");
  const src = getBannerPublicUrl(bannerKey, ext);

  return (
    <div className={styles.wrap}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img
        src={src}
        alt={alt}
        className={styles.img}
        onError={() => {
          if (ext === "gif") setExt("png");
          else if (ext === "png") setExt("webp");
        }}
      />
    </div>
  );
}
