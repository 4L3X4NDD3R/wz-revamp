"use client";

import Image from "next/image";
import { motion, useReducedMotion } from "motion/react";
import { BRAND } from "@/lib/brand";
import styles from "./Hero.module.css";

export function Hero() {
  const reduce = useReducedMotion();
  const downloadUrl = BRAND.launcherDownloadUrl;

  return (
    <section className={styles.hero}>
      <Image
        src={BRAND.background}
        alt=""
        fill
        priority
        className={styles.bg}
        sizes="100vw"
      />
      <div className={styles.scrim} />
      <div className={`shell ${styles.content}`}>
        <motion.div
          className={styles.copy}
          initial={reduce ? false : { opacity: 0, y: 18 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.55, ease: [0.16, 1, 0.3, 1] }}
        >
          <Image
            src={BRAND.logo}
            alt={BRAND.name}
            width={96}
            height={96}
            className={styles.logo}
            priority
          />
          <p className={styles.brand}>{BRAND.name}</p>
          <h1 className={styles.title}>{BRAND.tagline}</h1>
          <p className={styles.sub}>{BRAND.supportLine}</p>

          <div className={styles.actions}>
            {downloadUrl ? (
              <a
                href={downloadUrl}
                className={styles.download}
                download
                target="_blank"
                rel="noreferrer"
              >
                Descargar launcher
              </a>
            ) : (
              <a href={BRAND.discord} className={styles.download} target="_blank" rel="noreferrer">
                Unirse a Discord
              </a>
            )}
            <a href={BRAND.discord} className={styles.secondary} target="_blank" rel="noreferrer">
              Discord
            </a>
          </div>
        </motion.div>
      </div>
    </section>
  );
}
