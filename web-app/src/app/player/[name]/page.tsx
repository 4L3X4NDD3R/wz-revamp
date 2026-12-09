import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { CallingCardBanner } from "@/components/landing/CallingCardBanner";
import { SiteFooter } from "@/components/landing/SiteFooter";
import { SiteHeader } from "@/components/landing/SiteHeader";
import { formatKd, formatMoney, formatPlaytime } from "@/lib/format";
import { getPlayerProfile } from "@/lib/player-stats";
import styles from "./page.module.css";

type PageProps = {
  params: Promise<{ name: string }>;
};

function siteOrigin(): string {
  return process.env.NEXT_PUBLIC_SITE_URL?.replace(/\/$/, "") || "http://localhost:3000";
}

export async function generateMetadata({ params }: PageProps): Promise<Metadata> {
  const { name: raw } = await params;
  const name = decodeURIComponent(raw).trim();
  const origin = siteOrigin();
  const ogImage = `${origin}/api/og/${encodeURIComponent(name)}`;

  return {
    title: name,
    description: `Warzone player card for ${name}`,
    openGraph: {
      title: `${name} | Warzone`,
      description: `Stats and weapon breakdown for ${name}`,
      images: [{ url: ogImage, width: 700, height: 110 }],
      type: "profile",
    },
    twitter: {
      card: "summary_large_image",
      title: `${name} | Warzone`,
      description: `Stats and weapon breakdown for ${name}`,
      images: [ogImage],
    },
  };
}

export default async function PlayerPage({ params }: PageProps) {
  const { name: raw } = await params;
  const name = decodeURIComponent(raw).trim();
  if (!name) notFound();

  let profile;
  try {
    profile = await getPlayerProfile(name);
  } catch {
    return (
      <>
        <SiteHeader />
        <main className="shell" style={{ padding: "2rem 0" }}>
          <p className={styles.error}>Database unavailable.</p>
        </main>
        <SiteFooter />
      </>
    );
  }

  if (!profile) notFound();

  const ogPath = `/api/og/${encodeURIComponent(profile.name)}`;

  return (
    <>
      <SiteHeader />
      <main className="shell" style={{ padding: "2rem 0 3rem" }}>
        <section className={styles.panel}>
          <p className={styles.eyebrow}>Player card</p>
          <h1 className={styles.title}>{profile.name}</h1>
          <p className={styles.clan}>{profile.clanName ?? "Sin clan"}</p>

          <CallingCardBanner
            bannerKey={profile.equippedBanner}
            alt={`${profile.name} calling card`}
          />

          <div className={styles.preview}>
            <p className={styles.previewLabel}>Share card (static)</p>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={ogPath} alt={`${profile.name} OG card`} width={700} height={110} />
          </div>

          <div className={styles.grid}>
            <Stat label="Kills" value={String(profile.kills)} />
            <Stat label="Deaths" value={String(profile.deaths)} />
            <Stat label="K/D" value={formatKd(profile.kills, profile.deaths)} />
            <Stat label="Captures" value={String(profile.captures)} />
            <Stat label="Score" value={String(profile.score)} />
            <Stat label="Money" value={formatMoney(profile.money)} />
            <Stat label="Playtime" value={formatPlaytime(profile.playtime)} />
            <Stat label="Banner" value={profile.equippedBanner} />
          </div>

          <div className={styles.weapons}>
            <h2>Weapons</h2>
            {profile.weapons.length === 0 ? (
              <p className={styles.empty}>No weapon kills recorded.</p>
            ) : (
              <ul>
                {profile.weapons.map((w) => (
                  <li key={w.weapon}>
                    <span>{w.name}</span>
                    <strong>{w.kills}</strong>
                  </li>
                ))}
              </ul>
            )}
          </div>

          <p className={styles.share}>
            Share link for Discord/Twitter:{" "}
            <code>
              {siteOrigin()}/player/{encodeURIComponent(profile.name)}
            </code>
          </p>
        </section>
      </main>
      <SiteFooter />
    </>
  );
}

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className={styles.stat}>
      <span>{label}</span>
      <strong>{value}</strong>
    </div>
  );
}
