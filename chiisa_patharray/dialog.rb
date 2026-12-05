# encoding: UTF-8
# Chiisa Path Array - dialog setelan satu layar (UI::HtmlDialog).
#
# Kenapa HtmlDialog: UI.inputbox tidak punya cara menonaktifkan field, jadi
# field "jumlah objek" dan "jarak antar objek" tidak mungkin dibuat saling
# mati di dialog native. Di sini field yang tidak relevan benar-benar
# di-disable sesuai mode, plus ada ringkasan hidup (jumlah objek, sisa,
# batas maksimum menurut panjang path).
#
# Kalau UI::HtmlDialog tidak tersedia (SketchUp sangat lama), tool memakai
# dialog native cadangan supaya plugin tetap bisa dipakai.

require 'json'

module Chiisa
  module PathArray
    class SettingsDialog
      def self.available?
        defined?(UI::HtmlDialog) ? true : false
      end

      def initialize(values)
        @values = values || {}
        @block = nil
        @dialog = nil
      end

      def open?
        !@dialog.nil?
      end

      # block dipanggil dengan Hash (hasil) atau nil (batal).
      def show(&block)
        @block = block
        @dialog = UI::HtmlDialog.new(
          :dialog_title    => 'Chiisa Path Array',
          :preferences_key => 'ChiisaPathArraySettings',
          :scrollable      => false,
          :resizable       => false,
          :width           => 470,
          :height          => 440
        )
        @dialog.set_html(html)
        @dialog.add_action_callback('apply') do |_context, payload|
          handle_apply(payload)
        end
        @dialog.add_action_callback('cancel') do |_context, _payload|
          handle_cancel
        end
        begin
          @dialog.center
        rescue StandardError
          nil
        end
        @dialog.show
        true
      end

      # Tutup tanpa memanggil blok (dipakai saat tool mati / Esc).
      def close
        @block = nil
        dialog = @dialog
        @dialog = nil
        return if dialog.nil?
        begin
          dialog.close
        rescue StandardError
          nil
        end
      end

      def cancel
        handle_cancel
      end

      private

      def handle_apply(payload)
        data = nil
        begin
          data = JSON.parse(payload.to_s)
        rescue StandardError
          data = nil
        end
        block = @block
        @block = nil
        close
        block.call(data) if block
      end

      def handle_cancel
        block = @block
        @block = nil
        close
        block.call(nil) if block
      end

      def html
        path_mm = (@values[:path_mm] || 0.0).to_f
        objects = (@values[:objects] || 1).to_i
        objects = 1 if objects < 1
        spacing_mm = (@values[:spacing_mm] || 100.0).to_f
        spacing_mm = 100.0 if spacing_mm <= 0.0
        wanted = @values[:wanted].to_i
        wanted_text = wanted < 1 ? "''" : wanted.to_s
        mode = Layout.mode_key(@values[:mode])
        axis = Layout.axis_key(@values[:axis])
        attach = Layout.attach_key(@values[:attach])

        template = HTML_TEMPLATE.dup
        template = template.gsub('__PATH__', sprintf('%.4f', path_mm))
        template = template.gsub('__OBJECTS__', objects.to_s)
        template = template.gsub('__SPACING__', sprintf('%.4f', spacing_mm))
        template = template.gsub('__WANTED__', wanted_text)
        template = template.gsub('__MODE__', mode)
        template = template.gsub('__AXIS__', axis)
        template = template.gsub('__ATTACH__', attach)
        template
      end

      HTML_TEMPLATE = <<'HTML'
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Chiisa Path Array</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; padding: 14px 16px; font-family: "Segoe UI", Tahoma, sans-serif;
         font-size: 13px; color: #1f2933; background: #f7f9fb; }
  h1 { font-size: 13px; margin: 0 0 12px; font-weight: 600; }
  .row { display: flex; align-items: center; margin-bottom: 10px; }
  .row > label { flex: 0 0 196px; padding-right: 10px; }
  .ctl { flex: 1 1 auto; }
  input[type=number], select { width: 100%; padding: 5px 6px; font-size: 13px;
         border: 1px solid #c3ccd6; border-radius: 3px; background: #fff; color: #1f2933; }
  input:disabled, select:disabled { background: #e9edf1; color: #98a2b0; border-color: #d5dbe2; }
  .seg { display: flex; }
  .seg button { flex: 1; padding: 6px 8px; font-size: 12px; border: 1px solid #c3ccd6;
        background: #fff; color: #33475b; cursor: pointer; }
  .seg button:first-child { border-radius: 3px 0 0 3px; }
  .seg button:last-child { border-radius: 0 3px 3px 0; border-left: 0; }
  .seg button.on { background: #2f6fd0; border-color: #2f6fd0; color: #fff; font-weight: 600; }
  #summary { margin: 12px 0 4px; padding: 8px 10px; background: #eef4fc;
        border: 1px solid #cfe0f7; border-radius: 4px; font-size: 12px;
        color: #1d4f8f; line-height: 1.55; min-height: 46px; }
  #summary .warn { color: #a8500f; }
  .buttons { text-align: right; margin-top: 10px; }
  .buttons button { min-width: 86px; padding: 6px 14px; font-size: 13px; border-radius: 3px;
        border: 1px solid #c3ccd6; background: #fff; cursor: pointer; }
  .buttons button.primary { background: #2f6fd0; border-color: #2f6fd0; color: #fff;
        font-weight: 600; }
</style>
</head>
<body>
<h1>Chiisa Path Array</h1>

<div class="row">
  <label>Mode jarak</label>
  <div class="ctl seg">
    <button id="bDiv" type="button">Bagi rata</button>
    <button id="bSp" type="button">Jarak tetap</button>
  </div>
</div>

<div class="row" id="rowObjects">
  <label>Jumlah objek</label>
  <div class="ctl"><input id="objects" type="number" min="1" step="1" value="__OBJECTS__"></div>
</div>

<div class="row" id="rowSpacing">
  <label>Jarak antar objek (mm)</label>
  <div class="ctl"><input id="spacing" type="number" min="0.01" step="1" value="__SPACING__"></div>
</div>

<div class="row" id="rowWanted">
  <label>Jumlah objek (kosong = semua)</label>
  <div class="ctl"><input id="wanted" type="number" min="1" step="1" placeholder="otomatis"></div>
</div>

<div class="row">
  <label>Sumbu maju objek</label>
  <div class="ctl">
    <select id="axis">
      <option value="X">X</option>
      <option value="Y">Y</option>
      <option value="Z">Z</option>
    </select>
  </div>
</div>

<div class="row">
  <label>Titik tempel</label>
  <div class="ctl">
    <select id="attach">
      <option value="origin">Origin group</option>
      <option value="bbox_bottom">Alas bbox</option>
      <option value="bbox_center">Tengah bbox</option>
    </select>
  </div>
</div>

<div id="summary"></div>

<div class="buttons">
  <button id="cancel" type="button">Batal</button>
  <button id="ok" type="button" class="primary">Preview</button>
</div>

<script>
(function () {
  var PATH_MM = __PATH__;
  var mode = '__MODE__';
  var elObjects = document.getElementById('objects');
  var elSpacing = document.getElementById('spacing');
  var elWanted = document.getElementById('wanted');

  elObjects.value = __OBJECTS__;
  elSpacing.value = __SPACING__;
  elWanted.value = __WANTED__;
  document.getElementById('axis').value = '__AXIS__';
  document.getElementById('attach').value = '__ATTACH__';

  function num(el) {
    var v = parseFloat(el.value);
    return isFinite(v) ? v : null;
  }

  function fmt(v) {
    return (Math.round(v * 100) / 100).toString();
  }

  function setMode(next) {
    mode = next;
    var bagiRata = (next === 'divide');
    document.getElementById('bDiv').className = bagiRata ? 'on' : '';
    document.getElementById('bSp').className = bagiRata ? '' : 'on';
    document.getElementById('rowObjects').style.display = bagiRata ? 'flex' : 'none';
    document.getElementById('rowSpacing').style.display = bagiRata ? 'none' : 'flex';
    document.getElementById('rowWanted').style.display = bagiRata ? 'none' : 'flex';
    update();
  }

  function update() {
    var text = '';
    var warn = '';
    if (mode === 'divide') {
      var n = num(elObjects);
      n = (n === null || n < 1) ? 1 : Math.round(n);
      var jarak = n > 1 ? PATH_MM / (n - 1) : 0;
      text = 'path ' + fmt(PATH_MM) + ' mm &middot; ' + n + ' objek &middot; jarak ' +
             fmt(jarak) + ' mm';
      if (n === 1) { warn = 'hanya 1 objek, tidak ada jarak.'; }
    } else {
      var d = num(elSpacing);
      if (d === null || d <= 0) {
        text = 'isi jarak antar objek dulu.';
        warn = 'jarak harus lebih besar dari 0.';
      } else {
        var maks = Math.floor(PATH_MM / d + 1e-9) + 1;
        var minta = num(elWanted);
        var pakai = (minta !== null && minta >= 1)
          ? Math.min(Math.round(minta), maks) : maks;
        var sisa = PATH_MM - (pakai - 1) * d;
        text = 'path ' + fmt(PATH_MM) + ' mm &middot; ' + pakai + ' objek &middot; sisa ' +
               fmt(sisa) + ' mm &middot; maks ' + maks + ' objek';
        if (minta !== null && minta >= 1 && Math.round(minta) > maks) {
          warn = 'permintaan ' + Math.round(minta) + ' objek dipotong ke ' + maks +
                 ' karena batas panjang path.';
        } else if (maks === 1) {
          warn = 'cuma 1 objek: jarak lebih panjang dari path.';
        }
      }
    }
    document.getElementById('summary').innerHTML =
      text + (warn ? '<br><span class="warn">' + warn + '</span>' : '');
  }

  function payload() {
    var minta = (mode === 'spacing') ? num(elWanted) : null;
    return {
      mode: mode,
      objects: (mode === 'divide') ? Math.round(num(elObjects) || 1) : null,
      wanted: (minta === null || minta < 1) ? null : Math.round(minta),
      spacing: (mode === 'spacing') ? num(elSpacing) : null,
      axis: document.getElementById('axis').value,
      attach: document.getElementById('attach').value
    };
  }

  function submit() { sketchup.apply(JSON.stringify(payload())); }
  function cancel() { sketchup.cancel(''); }

  document.getElementById('bDiv').onclick = function () { setMode('divide'); };
  document.getElementById('bSp').onclick = function () { setMode('spacing'); };
  document.getElementById('ok').onclick = submit;
  document.getElementById('cancel').onclick = cancel;
  elObjects.oninput = update;
  elSpacing.oninput = update;
  elWanted.oninput = update;
  document.getElementById('axis').onchange = update;

  document.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') { e.preventDefault(); submit(); }
    if (e.key === 'Escape') { e.preventDefault(); cancel(); }
  });

  setMode(mode);
  update();
})();
</script>
</body>
</html>
HTML
    end
  end
end
