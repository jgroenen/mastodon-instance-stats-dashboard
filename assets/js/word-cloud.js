// Woordwolk: plaatst de woorden van elke .word-cloud langs een spiraal vanuit
// het midden, grootste eerst; kleinere woorden vallen zo in de gaten ertussen.
// Zonder JavaScript blijft de gewone (gecentreerde) lijst staan.
(function () {
  "use strict";

  var PAD = 3;          // minimale ruimte tussen woorden (px)
  var RATIO = 0.38;     // hoogte/breedte van de spiraal: een liggend ovaal

  function overlaps(a, list) {
    for (var i = 0; i < list.length; i++) {
      var b = list[i];
      if (a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y) return true;
    }
    return false;
  }

  function layout(cloud) {
    var width = cloud.clientWidth;
    if (!width) return; // verborgen variant; volgt bij zichtbaar worden
    cloud.classList.add("word-cloud--placed");

    var items = Array.prototype.slice.call(cloud.children).map(function (el) {
      el.style.left = "0px";
      el.style.top = "0px";
      return { el: el, w: el.offsetWidth + PAD, h: el.offsetHeight + PAD, scale: parseFloat(el.style.getPropertyValue("--w")) || 0 };
    });
    items.sort(function (a, b) { return b.scale - a.scale || b.w - a.w; });

    var placed = [];
    var cx = width / 2;
    items.forEach(function (it) {
      var w = Math.min(it.w, width);
      for (var t = 0; t < 4000; t++) {
        var angle = t * 0.25;
        var r = 2 * angle;
        var box = {
          x: cx + r * Math.cos(angle) - w / 2,
          y: r * RATIO * Math.sin(angle) - it.h / 2,
          w: w,
          h: it.h
        };
        if (box.x < 0 || box.x + w > width) continue; // binnen de breedte blijven
        if (!overlaps(box, placed)) {
          it.box = box;
          placed.push(box);
          return;
        }
      }
    });

    // Verschuif zodat de bovenkant op 0 ligt en zet de hoogte van de wolk
    var top = Infinity, bottom = -Infinity;
    placed.forEach(function (b) { top = Math.min(top, b.y); bottom = Math.max(bottom, b.y + b.h); });
    items.forEach(function (it) {
      if (!it.box) { it.el.hidden = true; return; }
      it.el.hidden = false;
      it.el.style.left = it.box.x + PAD / 2 + "px";
      it.el.style.top = it.box.y - top + PAD / 2 + "px";
    });
    cloud.style.height = (placed.length ? bottom - top : 0) + "px";
  }

  function init() {
    var clouds = document.querySelectorAll(".word-cloud");
    var widths = new WeakMap();
    var ro = new ResizeObserver(function (entries) {
      entries.forEach(function (e) {
        var w = Math.round(e.contentRect.width);
        if (w && widths.get(e.target) !== w) {
          widths.set(e.target, w);
          layout(e.target);
        }
      });
    });
    clouds.forEach(function (c) { ro.observe(c); });
  }

  if (!("ResizeObserver" in window)) return;
  var ready = document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve();
  ready.then(init);
})();
