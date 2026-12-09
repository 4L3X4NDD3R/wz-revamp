// Home page: live server status + rankings. Data comes from /api/*.php.
(function () {
  "use strict";

  const $ = (id) => document.getElementById(id);
  const esc = (s) =>
    String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const playerUrl = (name) => "/jugador.html?name=" + encodeURIComponent(name);
  const fmtInt = (n) => Number(n || 0).toLocaleString("es-AR");
  const fmtMoney = (n) => "$" + fmtInt(n);
  const fmtTime = (secs) => {
    const s = Math.max(0, Math.floor(Number(secs) || 0));
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    return h > 0 ? h + " h " + m + " min" : m + " min";
  };
  const kd = (k, d) => (Number(k || 0) / Math.max(Number(d || 0), 1)).toFixed(2);

  async function getJson(url) {
    const res = await fetch(url, { headers: { Accept: "application/json" } });
    if (!res.ok) throw new Error(res.status);
    return res.json();
  }

  // ---------- server status ----------
  async function loadStatus() {
    let data;
    try {
      data = await getJson("/api/server.php");
    } catch {
      data = { online: false };
    }
    const state = $("status-state");
    const hero = $("hero-live");

    if (!data.online) {
      state.className = "state bad";
      state.textContent = "Sin respuesta";
      $("status-players").textContent = "—";
      $("status-max").textContent = "/ — jugadores";
      $("status-mode").textContent = "—";
      $("status-list").innerHTML = '<p class="empty">El servidor no responde. Revisá el Discord por mantenimiento.</p>';
      hero.innerHTML = 'El servidor no responde ahora.<br><a class="text-link" href="https://discord.gg/wCVXTPS7" target="_blank" rel="noreferrer">Ver avisos en Discord</a>';
      return;
    }

    const info = data.info;
    state.className = "state ok";
    state.textContent = "En línea";
    $("status-players").textContent = info.players;
    $("status-max").textContent = "/ " + info.maxPlayers + " jugadores";
    $("status-mode").textContent = info.gamemode || "—";
    $("status-updated").textContent = "Se actualiza cada 30 s";

    const players = Array.isArray(data.players) ? data.players : [];
    $("status-list").innerHTML = players.length
      ? players
          .sort((a, b) => b.score - a.score)
          .map((p) => '<a class="chip" href="' + playerUrl(p.name) + '">' + esc(p.name) + '<span class="num">' + fmtInt(p.score) + "</span></a>")
          .join("")
      : '<p class="empty">No hay nadie conectado. Sé el primero.</p>';

    hero.innerHTML = info.players > 0
      ? "<b>" + info.players + " jugando ahora</b><br>de " + info.maxPlayers + " lugares"
      : "<b>Servidor en línea</b><br>Todavía no hay nadie conectado";
  }

  // ---------- rankings ----------
  const TOPS = {
    kills: { head: ["Jugador", "Kills", "Muertes", "K/D"], row: (r) => [r.kills, r.deaths, kd(r.kills, r.deaths)], val: (r) => r.kills },
    captures: { head: ["Jugador", "Capturas"], row: (r) => [fmtInt(r.captures)], val: (r) => r.captures },
    score: { head: ["Jugador", "Score"], row: (r) => [fmtInt(r.score)], val: (r) => r.score },
    money: { head: ["Jugador", "Dinero"], row: (r) => [fmtMoney(r.money)], val: (r) => r.money },
    playtime: { head: ["Jugador", "Tiempo"], row: (r) => [fmtTime(r.playtime)], val: (r) => r.playtime },
  };
  let tops = null;
  let current = "kills";

  function renderTops() {
    const body = $("tops-body");
    if (!tops) {
      body.innerHTML = '<p class="table-empty">No se pudieron cargar los rankings. Probá de nuevo en un rato.</p>';
      return;
    }
    const def = TOPS[current];
    const rows = (tops[current] || []).filter((r) => Number(def.val(r)) > 0);
    if (!rows.length) {
      body.innerHTML = '<p class="table-empty">Temporada nueva: todavía no hay datos en este ranking.</p>';
      return;
    }
    const head = def.head
      .map((h, i) => "<th" + (i > 0 ? ' class="r' + (i > 1 ? " hide-sm" : "") + '"' : "") + ">" + h + "</th>")
      .join("");
    const html = rows
      .map((r, i) => {
        const cells = def
          .row(r)
          .map((c, j) => '<td class="r num' + (j > 0 ? " dim hide-sm" : "") + '">' + esc(c) + "</td>")
          .join("");
        return '<tr><td class="rank num">' + (i + 1) + '</td><td><a href="' + playerUrl(r.name) + '">' + esc(r.name) + "</a></td>" + cells + "</tr>";
      })
      .join("");
    body.innerHTML = '<table class="table"><thead><tr><th class="rank">#</th>' + head + "</tr></thead><tbody>" + html + "</tbody></table>";
  }

  async function loadTops() {
    try {
      tops = await getJson("/api/tops.php");
    } catch {
      tops = null;
    }
    renderTops();
  }

  $("tops-tabs").addEventListener("click", (e) => {
    const btn = e.target.closest("[data-tab]");
    if (!btn) return;
    current = btn.dataset.tab;
    document.querySelectorAll("#tops-tabs .tab").forEach((t) => t.setAttribute("aria-selected", String(t === btn)));
    renderTops();
  });

  // ---------- copy address ----------
  document.addEventListener("click", async (e) => {
    const btn = e.target.closest("[data-copy]");
    if (!btn) return;
    try {
      await navigator.clipboard.writeText(btn.dataset.copy);
      btn.textContent = "Copiado";
    } catch {
      btn.textContent = "Copialo a mano";
    }
    setTimeout(() => (btn.textContent = "Copiar"), 1800);
  });

  loadStatus();
  loadTops();
  setInterval(loadStatus, 30000);
})();
