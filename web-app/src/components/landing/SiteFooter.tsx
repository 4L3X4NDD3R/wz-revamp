import { BRAND } from "@/lib/brand";
import styles from "./SiteFooter.module.css";

export function SiteFooter() {
  return (
    <footer className={styles.footer}>
      <div className={`shell ${styles.inner}`}>
        <div>
          <p className={styles.brand}>{BRAND.name}</p>
          <p className={styles.copy}>{BRAND.tagline} - stats publicas y cards para Discord.</p>
        </div>
        <a href={BRAND.discord} target="_blank" rel="noreferrer" className={styles.cta}>
          Unirse a Discord
        </a>
      </div>
    </footer>
  );
}
