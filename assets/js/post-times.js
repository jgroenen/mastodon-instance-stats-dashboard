// Posttijden: zet de profielfoto in elk bolletje en toont bij hover (of tik)
// een kaartje met de post.
// De teksten staan één keer in <script id="post-index"> (zie dashboard.html);
// elk bolletje verwijst ernaar met data-n. Zonder JavaScript blijft de title.
(function () {
  "use strict";

  var source = document.getElementById("post-index");
  if (!source) return;
  var index = JSON.parse(source.textContent);
  var posts = index.posts, avatars = index.avatars || [];

  var fmt = new Intl.DateTimeFormat("nl-NL", {
    timeZone: "Europe/Amsterdam", weekday: "short", day: "numeric", month: "short",
    hour: "2-digit", minute: "2-digit"
  });

  var tip = document.createElement("div");
  tip.className = "post-tip";
  tip.hidden = true;
  document.body.appendChild(tip);

  var SHOW_DELAY = 500; // ms stilstaan op een bolletje voor het kaartje verschijnt
  var current = null;
  var hideTimer = null;
  var showTimer = null;

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function show(dot) {
    var p = posts[+dot.dataset.n];
    if (!p) return;
    clearTimeout(hideTimer);
    if (current === dot && !tip.hidden) return;
    current = dot;

    var meta = el("div", "post-tip__meta");
    if (avatars[p[7]]) {
      var img = el("img", "avatar");
      img.src = avatars[p[7]];
      img.alt = "";
      meta.append(img);
    }
    meta.append(el("span", null, p[0] + " · " + fmt.format(new Date(p[2]))));
    tip.replaceChildren(
      meta,
      el("p", "post-tip__text", p[3]),
      (function () {
        var foot = el("div", "post-tip__foot");
        foot.append(el("span", null, "★ " + p[4] + "  ⟲ " + p[5] + "  ↩ " + p[6]));
        if (p[1]) {
          var a = el("a", null, "Bekijk post");
          a.href = p[1];
          a.target = "_blank";
          a.rel = "noopener";
          foot.append(a);
        }
        return foot;
      })()
    );
    tip.hidden = false;

    // Boven het bolletje, of eronder als er boven geen ruimte is; binnen het scherm
    var r = dot.getBoundingClientRect();
    var w = tip.offsetWidth, h = tip.offsetHeight, m = 8;
    var left = Math.min(Math.max(m, r.left + r.width / 2 - w / 2), document.documentElement.clientWidth - w - m);
    var top = r.top - h - m < m ? r.bottom + m : r.top - h - m;
    tip.style.left = left + window.scrollX + "px";
    tip.style.top = top + window.scrollY + "px";
  }

  function hideSoon() {
    clearTimeout(hideTimer);
    hideTimer = setTimeout(function () { tip.hidden = true; current = null; }, 200);
  }

  var dots = document.querySelectorAll(".post-times__cell > span[data-n]");
  dots.forEach(function (dot) {
    // Bolletje toont de profielfoto van het account; lichte (gefilterde) posts blijven effen
    var p = posts[+dot.dataset.n];
    if (p && avatars[p[7]] && !dot.classList.contains("is-marked")) {
      dot.style.backgroundImage = "url(" + JSON.stringify(avatars[p[7]]) + ")";
    }
    dot.removeAttribute("title"); // het kaartje vervangt de standaard-tooltip
    dot.parentElement.removeAttribute("title");
    dot.addEventListener("pointerenter", function (e) {
      if (e.pointerType !== "mouse") return; // aanraken: via click, zonder vertraging
      clearTimeout(showTimer);
      showTimer = setTimeout(function () { show(dot); }, SHOW_DELAY);
    });
    dot.addEventListener("pointerleave", function () { clearTimeout(showTimer); hideSoon(); });
    dot.addEventListener("click", function (e) { e.stopPropagation(); clearTimeout(showTimer); show(dot); });
  });
  tip.addEventListener("pointerenter", function () { clearTimeout(hideTimer); });
  tip.addEventListener("pointerleave", hideSoon);
  document.addEventListener("click", function (e) { if (!tip.contains(e.target)) { tip.hidden = true; current = null; } });
  document.addEventListener("keydown", function (e) { if (e.key === "Escape") tip.hidden = true; });
})();
