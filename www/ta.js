// ta.js · lo que Tierra Abierta hace en el navegador: zona horaria, cifras que cuentan, foto en grande y copiar la liga.
document.addEventListener('DOMContentLoaded', function () {
  var $ = window.jQuery;
  if (!$) return;

  // En el celular los filtros abren plegados, para que el mapa quede a la vista sin tanto recorrido.
  if (window.innerWidth <= 760) $('.ta-filtros-d').removeAttr('open');

  // En el celular, al elegir una pestaña el menú se cierra solo.
  $(document).on('click', '.navbar-collapse .nav-link', function () {
    if (!$(this).closest('.navbar-collapse').hasClass('show')) return;
    var boton = document.querySelector('.navbar-toggle, .navbar-toggler');
    if (boton) boton.click();
  });

  // 1. La zona horaria de quien mira: las fechas se muestran en su hora, no en la del servidor.
  $(document).on('shiny:connected', function () {
    var z = '';
    try { z = Intl.DateTimeFormat().resolvedOptions().timeZone || ''; } catch (e) { z = ''; }
    Shiny.setInputValue('tz', z);
  });

  // 2. Las cifras cuentan desde el valor anterior hasta el nuevo (menos de medio segundo, sin rebote).
  var previo = {};
  var quieto = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  function escribe(el, v) {
    var d = parseInt(el.getAttribute('data-d') || '0', 10);
    el.textContent = v.toLocaleString('en-US', { minimumFractionDigits: d, maximumFractionDigits: d }) + (el.getAttribute('data-suf') || '');
  }
  function anima(el) {
    var k = el.getAttribute('data-k'), txt = el.getAttribute('data-v');
    if (!k || txt === null || txt === '') { if (k) delete previo[k]; return; }
    var a = parseFloat(txt), de = previo[k];
    previo[k] = a;
    if (quieto || de === undefined || de === a || !isFinite(a)) return;
    var t0 = null, dur = 460;
    function paso(t) {
      if (t0 === null) t0 = t;
      var p = Math.min(1, (t - t0) / dur), e = 1 - Math.pow(1 - p, 3);
      escribe(el, de + (a - de) * e);
      if (p < 1 && document.body.contains(el)) requestAnimationFrame(paso); else if (document.body.contains(el)) escribe(el, a);
    }
    requestAnimationFrame(paso);
  }
  $(document).on('shiny:value', function (ev) {
    var destino = ev.target;
    setTimeout(function () { $(destino).find('[data-k]').each(function () { anima(this); }); }, 30);
  });

  // «hace 5 min» se mantiene al día aquí, sin volver a pedir la lista. Usa la hora del servidor (la manda la app al
  // conectar) para no depender del reloj de cada teléfono. Mismas palabras que hace() en utils.R.
  var desfase = 0;
  function hace(ts, ahora) {
    var s = ahora - ts;
    if (!isFinite(s)) return '';
    if (s < 50) return 'hace un momento';
    if (s < 3600) return 'hace ' + Math.max(1, Math.round(s / 60)) + ' min';
    if (s < 86400) return 'hace ' + Math.round(s / 3600) + ' h';
    if (s < 172800) return 'ayer';
    return 'hace ' + Math.round(s / 86400) + ' días';
  }
  function refresca() {
    var ahora = Date.now() / 1000 + desfase;
    document.querySelectorAll('[data-ts]').forEach(function (el) {
      var t = hace(parseFloat(el.getAttribute('data-ts')), ahora);
      if (t && el.textContent !== t) el.textContent = t;
    });
  }
  setInterval(refresca, 30000);
  if (window.Shiny && Shiny.addCustomMessageHandler) {
    Shiny.addCustomMessageHandler('ta_hora', function (t) { if (isFinite(t)) desfase = t - Date.now() / 1000; });
  }

  // 3. Foto en grande: un toque la abre, otro toque o Escape la cierra.
  $(document).on('click', '.ta-ampliable', function () {
    var luz = $('<div class="ta-luz" role="dialog" aria-label="Foto en grande"><img alt="Foto del reporte"></div>');
    luz.find('img').attr('src', this.currentSrc || this.src);
    luz.on('click', function () { luz.remove(); });
    $('body').append(luz);
  });
  $(document).on('keydown', function (e) {
    if (e.key === 'Escape' && $('.ta-luz').length) { $('.ta-luz').remove(); e.stopPropagation(); }
    if (e.key === 'Enter' && $(e.target).hasClass('ta-ampliable')) $(e.target).trigger('click');
  });

  // Los mapas no atrapan la rueda ni el dedo mientras se recorre la página: la rueda acerca el mapa sólo después de
  // hacerle clic, y en el celular el mapa se mueve con dos dedos (con uno se sigue bajando por la página).
  window.taMapa = function (map, el) {
    var aviso = document.createElement('div'), reloj = null;
    aviso.className = 'ta-mapa-aviso';
    el.appendChild(aviso);
    function di(txt) {
      aviso.textContent = txt; aviso.classList.add('ve');
      clearTimeout(reloj); reloj = setTimeout(function () { aviso.classList.remove('ve'); }, 1500);
    }
    map.scrollWheelZoom.disable();
    map.on('click', function () { map.scrollWheelZoom.enable(); });
    map.on('mouseout', function () { map.scrollWheelZoom.disable(); });
    el.addEventListener('wheel', function () { if (!map.scrollWheelZoom.enabled()) di('Haz clic en el mapa para acercarte con la rueda'); }, { passive: true });
    var tactil = window.matchMedia && window.matchMedia('(pointer: coarse)').matches;
    if (tactil && map.dragging) {
      map.dragging.disable();
      el.addEventListener('touchmove', function (e) {
        if (e.touches && e.touches.length === 1 && !map.dragging.enabled()) di('Usa dos dedos para mover el mapa');
      }, { passive: true });
      map.on('fullscreenchange', function () {
        if (map.isFullscreen && map.isFullscreen()) map.dragging.enable(); else map.dragging.disable();
      });
    }
  };

  // Un archivo que no resultó ser foto deja de intentarse como imagen y queda su liga.
  window.taNoEsFoto = function (img) {
    var liga = img.parentNode && img.parentNode.querySelector('.ta-abre');
    if (liga) liga.hidden = false;
    img.remove();
  };

  // 4. Copiar la liga directa a un reporte.
  window.taCopia = function (folio, boton) {
    var liga = location.origin + location.pathname + '?folio=' + folio;
    var listo = function () {
      var antes = boton.textContent; boton.textContent = 'Liga copiada';
      setTimeout(function () { boton.textContent = antes; }, 1800);
    };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(liga).then(listo, function () { window.prompt('Copia la liga:', liga); });
    else window.prompt('Copia la liga:', liga);
  };
});
