"use client";

import Image from "next/image";
import Link from "next/link";
import { BRAND } from "@/lib/brand";
import styles from "./SiteHeader.module.css";

export function SiteHeader() {
  return (
    <header className={styles.header}>
      <div className={`shell ${styles.inner}`}>
        <Link href="/" className={styles.brand}>
          <Image
            src={BRAND.logo}
            alt={BRAND.name}
            width={36}
            height={36}
            className={styles.logo}
            priority
          />
          <span>{BRAND.name}</span>
        </Link>
        <nav className={styles.nav}>
          {BRAND.launcherDownloadUrl ? (
            <a
              href={BRAND.launcherDownloadUrl}
              className={styles.download}
              download
              target="_blank"
              rel="noreferrer"
            >
              Descargar
            </a>
          ) : null}
          <a href="#search">Buscar</a>
          <a href="#status">Estado</a>
          <a href="#tops">Tops</a>
          <a
            href={BRAND.discord}
            target="_blank"
            rel="noreferrer"
            className={styles.discord}
          >
            Discord
          </a>
        </nav>
      </div>
    </header>
  );
}
