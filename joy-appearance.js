/* joy-appearance.js — per-device Appearance for Joy Clearance.
   Settings live in this phone/laptop's own storage (nothing goes to the database).
   Runs in <head> so the saved look is applied before the page paints. */
(function () {
  var KEY = 'joyClearance.appearance.v1';
  var PHOTO_KEY = 'joyClearance.appearance.photo.v1';
  var DEF = { mat: 'glass', accent: 'yellow', canvas: 'cream', scale: 'md', density: 'comfortable', bgtype: 'colour', blur: 18, dim: 34 };
  var ALLOWED = {
    mat: ['glass', 'solid'],
    accent: ['yellow', 'amber', 'terracotta', 'sage', 'slate', 'plum'],
    canvas: ['cream', 'grey', 'white'],
    scale: ['sm', 'md', 'lg', 'xl'],
    density: ['comfortable', 'compact'],
    bgtype: ['colour', 'photo']
  };
  var root = document.documentElement;

  function read(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function write(k, v) { try { localStorage.setItem(k, v); return true; } catch (e) { return false; } }

  var P = (function () {
    var o = {}; try { o = JSON.parse(read(KEY) || '{}') || {}; } catch (e) {}
    var r = {};
    Object.keys(DEF).forEach(function (k) {
      var v = o[k];
      if (ALLOWED[k]) r[k] = ALLOWED[k].indexOf(v) > -1 ? v : DEF[k];
      else r[k] = (typeof v === 'number' && isFinite(v)) ? Math.max(0, Math.min(k === 'blur' ? 40 : 80, v)) : DEF[k];
    });
    return r;
  })();

  function save() { write(KEY, JSON.stringify(P)); }

  function apply() {
    var photo = read(PHOTO_KEY) || '';
    root.dataset.mat = P.mat;
    root.dataset.accent = P.accent;
    root.dataset.canvas = P.canvas;
    root.dataset.scale = P.scale;
    root.dataset.density = P.density;
    root.dataset.bgtype = (P.bgtype === 'photo' && photo) ? 'photo' : 'colour';
    root.style.setProperty('--bgblur', P.blur + 'px');
    root.style.setProperty('--bgdim', String(P.dim / 100));
    if (photo) root.style.setProperty('--bgphoto', 'url("' + photo + '")');
    else root.style.removeProperty('--bgphoto');
    syncControls();
  }

  /* ---------- panel ---------- */
  var panel, scrim, openerBtn;

  function opts(pref, items) {
    return '<div class="ap-opts" data-pref="' + pref + '">' + items.map(function (i) {
      return '<button class="ap-opt" type="button" data-v="' + i[0] + '">' + i[1] + '</button>';
    }).join('') + '</div>';
  }

  function build() {
    scrim = document.createElement('div'); scrim.className = 'ap-scrim';
    panel = document.createElement('aside');
    panel.className = 'ap'; panel.setAttribute('role', 'dialog'); panel.setAttribute('aria-label', 'Appearance settings');
    var sw = [['yellow', '#f7b916', 'JOY yellow'], ['amber', '#d88b0b', 'Amber'], ['terracotta', '#c75c3c', 'Terracotta'], ['sage', '#6b8f5e', 'Sage'], ['slate', '#4a6fa5', 'Slate blue'], ['plum', '#8b5a7c', 'Plum']];
    var cv = [['cream', '#f4eee4', 'Cream'], ['grey', '#f1f1ef', 'Grey'], ['white', '#fafafa', 'White']];
    panel.innerHTML =
      '<div class="ap-head"><h2>Appearance</h2><button class="ap-x" type="button" aria-label="Close">&#10005;</button></div>' +
      '<div class="ap-field"><span class="ap-lbl">Material</span>' + opts('mat', [['glass', 'Liquid glass'], ['solid', 'Solid']]) +
        '<div class="ap-hint">Solid is used automatically if you have reduced transparency on your device.</div></div>' +
      '<div class="ap-field"><span class="ap-lbl">Accent</span><div class="ap-opts" data-pref="accent">' +
        sw.map(function (s) { return '<button class="ap-sw" type="button" data-v="' + s[0] + '" style="background:' + s[1] + '" aria-label="' + s[2] + '"></button>'; }).join('') + '</div></div>' +
      '<div class="ap-field"><span class="ap-lbl">Background</span><div class="ap-opts" id="apCanvas">' +
        cv.map(function (s) { return '<button class="ap-cv" type="button" data-v="' + s[0] + '" style="background:' + s[1] + '" aria-label="' + s[2] + '"></button>'; }).join('') +
        '<button class="ap-thumb ap-up" id="apPhoto" type="button" aria-label="Use my own photo" hidden>+</button>' +
        '<input type="file" id="apFile" accept="image/*" hidden></div>' +
        '<div class="ap-hint" id="apPhotoHint">Choose a colour. Your own photo can be added by Sheikh Azrul, Qayyum or Shazwan.</div>' +
        '<div id="apPhotoCtl" hidden>' +
          '<div class="ap-slider"><label for="apBlur">Blur</label><input type="range" id="apBlur" min="0" max="40" step="1"><output id="apBlurOut"></output></div>' +
          '<div class="ap-slider"><label for="apDim">Fade</label><input type="range" id="apDim" min="0" max="80" step="1"><output id="apDimOut"></output></div>' +
          '<div class="ap-hint">More blur and fade keeps the numbers readable.</div></div></div>' +
      '<div class="ap-field"><span class="ap-lbl">Text size</span>' + opts('scale', [['sm', 'Small'], ['md', 'Default'], ['lg', 'Large'], ['xl', 'Largest']]) + '</div>' +
      '<div class="ap-field"><span class="ap-lbl">Density</span>' + opts('density', [['comfortable', 'Comfortable'], ['compact', 'Compact']]) + '</div>' +
      '<div class="ap-hint">These settings are saved on this phone or laptop only.</div>' +
      '<button class="btn ap-reset" id="apReset" type="button">Reset to default</button>';
    document.body.appendChild(scrim);
    document.body.appendChild(panel);

    panel.addEventListener('click', function (e) {
      var b = e.target.closest('[data-v]'); if (!b) return;
      var g = b.closest('[data-pref]');
      if (g) { P[g.dataset.pref] = b.dataset.v; save(); apply(); return; }
      if (b.closest('#apCanvas')) { P.canvas = b.dataset.v; P.bgtype = 'colour'; save(); apply(); }
    });
    panel.querySelector('.ap-x').addEventListener('click', hide);
    scrim.addEventListener('click', hide);
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && panel.classList.contains('on')) hide(); });
    panel.querySelector('#apReset').addEventListener('click', function () {
      Object.keys(DEF).forEach(function (k) { P[k] = DEF[k]; });
      try { localStorage.removeItem(PHOTO_KEY); } catch (e) {}
      save(); apply();
    });
    function slider(id, outId, key) {
      var s = panel.querySelector('#' + id), o = panel.querySelector('#' + outId);
      s.addEventListener('input', function () { P[key] = +s.value; o.textContent = s.value; apply(); });
      s.addEventListener('change', save);
    }
    slider('apBlur', 'apBlurOut', 'blur'); slider('apDim', 'apDimOut', 'dim');

    var file = panel.querySelector('#apFile');
    panel.querySelector('#apPhoto').addEventListener('click', function () { file.click(); });
    file.addEventListener('change', function () {
      var f = file.files && file.files[0]; file.value = ''; if (!f) return;
      shrink(f, function (url) {
        if (!url || !write(PHOTO_KEY, url)) { setHint('That photo is too large for this device. Try a smaller one.'); return; }
        P.bgtype = 'photo'; save(); apply(); setHint('Your photo is set. Use Blur and Fade to keep numbers easy to read.');
      });
    });
  }

  function setHint(t) { var h = panel && panel.querySelector('#apPhotoHint'); if (h) h.textContent = t; }

  /* Only the three people who may set backgrounds in the Workboard can add a photo here too. */
  function canPhoto() {
    var w = document.getElementById('whoAmI');
    return !!(w && /azrul|qayyum|shazwan/i.test(w.textContent || ''));
  }

  function shrink(file, done) {
    var img = new Image(), url = URL.createObjectURL(file);
    img.onload = function () {
      var out = '';
      [[1400, .72], [1000, .62], [700, .55]].some(function (t) {
        var s = Math.min(1, t[0] / Math.max(img.width, img.height));
        var c = document.createElement('canvas'); c.width = Math.round(img.width * s); c.height = Math.round(img.height * s);
        c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
        out = c.toDataURL('image/jpeg', t[1]);
        return out.length < 700000;
      });
      URL.revokeObjectURL(url); done(out);
    };
    img.onerror = function () { URL.revokeObjectURL(url); done(''); };
    img.src = url;
  }

  function syncControls() {
    if (!panel) return;
    ['mat', 'accent', 'scale', 'density'].forEach(function (k) {
      var g = panel.querySelector('[data-pref="' + k + '"]'); if (!g) return;
      [].forEach.call(g.querySelectorAll('[data-v]'), function (b) { b.setAttribute('aria-pressed', String(b.dataset.v === P[k])); });
    });
    var onPhoto = root.dataset.bgtype === 'photo';
    [].forEach.call(panel.querySelectorAll('#apCanvas .ap-cv'), function (b) { b.setAttribute('aria-pressed', String(!onPhoto && b.dataset.v === P.canvas)); });
    panel.querySelector('#apBlur').value = P.blur; panel.querySelector('#apBlurOut').textContent = P.blur;
    panel.querySelector('#apDim').value = P.dim; panel.querySelector('#apDimOut').textContent = P.dim;
    panel.querySelector('#apPhotoCtl').hidden = !onPhoto;
  }

  function show() {
    panel.querySelector('#apPhoto').hidden = !canPhoto();
    if (canPhoto() && !read(PHOTO_KEY)) setHint('Choose a colour, or tap + to use your own photo.');
    syncControls();
    panel.classList.add('on'); scrim.classList.add('on');
    panel.querySelector('.ap-x').focus();
  }
  function hide() {
    panel.classList.remove('on'); scrim.classList.remove('on');
    if (openerBtn) openerBtn.focus();
  }

  var ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="13.5" cy="6.5" r=".6"/><circle cx="17.5" cy="10.5" r=".6"/><circle cx="8.5" cy="7.5" r=".6"/><circle cx="6.5" cy="12.5" r=".6"/><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.93 0 1.65-.75 1.65-1.69 0-.44-.18-.83-.44-1.12-.29-.29-.44-.65-.44-1.13a1.64 1.64 0 0 1 1.67-1.67h2c3.05 0 5.55-2.5 5.55-5.55C21.97 6.01 17.46 2 12 2z"/></svg>';

  function boot() {
    build();
    var ctl = document.querySelector('.topbar .ctl');
    if (ctl) {
      openerBtn = document.createElement('button');
      openerBtn.id = 'apBtn'; openerBtn.type = 'button'; openerBtn.className = 'tbi';
      openerBtn.setAttribute('aria-label', 'Appearance'); openerBtn.title = 'Appearance';
      openerBtn.innerHTML = ICON;
      openerBtn.addEventListener('click', show);
      ctl.insertBefore(openerBtn, document.getElementById('refreshBtn') || ctl.firstChild);
    }
    apply();
  }

  apply();
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot); else boot();
})();
