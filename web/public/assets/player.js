// Player profile page: /jugador.html?name=<nick>
(function () {
  "use strict";

  const root = document.getElementById("player");
  const esc = (s) =>
    String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const fmtInt = (n) => Number(n || 0).toLocaleString("es-AR");
  const fmtTime = (secs) => {
    const s = Math.max(0, Math.floor(Number(secs) || 0));
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    return h > 0 ? h + " h " + m + " min" : m + " min";
  };
  const name = (new URLSearchParams(location.search).get("name") || "").trim();

  function fail(title, text) {
    root.innerHTML =
      '<section class="player-head"><h1>' + esc(title) + '</h1><p class="player-sub">' + esc(text) +
      '</p><form class="search" action="/jugador.html" method="get" style="margin-top:28px">' +
      '<input name="name" maxlength="24" placeholder="Buscar otro jugador" aria-label="Nombre del jugador" required>' +
      '<button type="submit">Buscar</button></form></section>';
  }

  async function load() {
    if (!name) return fail("Buscar jugador", "Escribí el nombre exacto con el que juega.");
    document.title = name + " · OG Warzone";

    let res;
    try {
      res = await fetch("/api/player.php?name=" + encodeURIComponent(name));
    } catch {
      return fail(name, "No se pudo consultar. Probá de nuevo en un rato.");
    }
    if (res.status === 404) return fail(name, "No hay ningún jugador con ese nombre.");
    if (!res.ok) return fail(name, "No se pudo consultar. Probá de nuevo en un rato.");
    const p = await res.json();

    const kd = (p.kills / Math.max(p.deaths, 1)).toFixed(2);
    const stats = [
      ["Kills", fmtInt(p.kills)],
      ["Muertes", fmtInt(p.deaths)],
      ["K/D", kd],
      ["Capturas", fmtInt(p.captures)],
      ["Score", fmtInt(p.score)],
      ["Dinero", "$" + fmtInt(p.money)],
      ["Tiempo jugado", fmtTime(p.playtime)],
      ["Clan", p.clanName || "Sin clan"],
    ];
    const max = Math.max(1, ...p.weapons.map((w) => w.kills));
    const weapons = p.weapons.length
      ? p.weapons
          .map((w) =>
            '<div class="bar-row"><span>' + esc(w.name) + '</span><div class="bar"><i style="width:' +
            Math.round((w.kills / max) * 100) + '%"></i></div><span class="num" style="text-align:right">' + fmtInt(w.kills) + "</span></div>")
          .join("")
      : '<p class="empty">Todavía no tiene kills registradas.</p>';

    root.innerHTML =
      '<section class="player-head">' +
      '<img class="player-banner" src="/calling-cards/banners/' + encodeURIComponent(p.banner) + '.gif" alt="Calling card de ' + esc(p.name) +
      '" onerror="this.src=\'/calling-cards/banners/warzone.gif\'">' +
      "<h1>" + esc(p.name) + "</h1>" +
      '<p class="player-sub">' + esc(p.clanName ? p.clanName : "Sin clan") + "</p></section>" +
      '<dl class="stat-grid">' + stats.map((s) => '<div class="stat"><dt>' + s[0] + '</dt><dd class="num">' + esc(s[1]) + "</dd></div>").join("") + "</dl>" +
      '<section class="weapons"><h2>Armas con más kills</h2>' + weapons + "</section>";
  }

  load();
})();
