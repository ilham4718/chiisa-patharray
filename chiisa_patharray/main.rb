# encoding: UTF-8
# Chiisa Path Array - menu, toolbar, preferensi.

require 'sketchup.rb'

module Chiisa
  module PathArray
    FOLDER        = File.dirname(File.expand_path(__FILE__))
    PREF_SECTION  = 'ChiisaPathArray'
    DEFAULT_OBJECTS = 8
    DEFAULT_SPACING_MM = 100.0
    VERSION_TEXT  = '0.2.1'

    def self.pref(name, default)
      value = nil
      begin
        value = Sketchup.read_default(PREF_SECTION, name, default)
      rescue StandardError
        value = default
      end
      value.nil? ? default : value
    end

    def self.set_pref(name, value)
      begin
        Sketchup.write_default(PREF_SECTION, name, value)
      rescue StandardError
        nil
      end
    end

    # Jumlah objek tersimpan. Versi lama menyimpan 'count' = N pembagi,
    # jadi dimigrasi ke N + 1 supaya hasil array lama tetap sama.
    def self.objects_default
      value = pref('objects', -1).to_i
      return value if value >= 1
      lama = pref('count', -1).to_i
      return lama + 1 if lama >= 1
      DEFAULT_OBJECTS
    end

    # 0 = "semua yang muat" (mode jarak tetap).
    def self.wanted_default
      value = pref('wanted', 0).to_i
      value < 1 ? 0 : value
    end

    def self.axis_pref
      Layout.axis_key(pref('axis', 'Z'))
    end

    def self.attach_pref
      Layout.attach_key(pref('attach', 'origin'))
    end

    def self.mode_pref
      Layout.mode_key(pref('mode', 'divide'))
    end

    def self.spacing_default
      value = pref('spacing', DEFAULT_SPACING_MM).to_f
      value < 1.0 ? DEFAULT_SPACING_MM : value
    end

    def self.start_tool
      model = Sketchup.active_model
      if model.nil?
        UI.messagebox('Belum ada model yang terbuka.')
        return
      end
      model.select_tool(Tool.new)
    end

    def self.run_selftest
      Selftest.run
    rescue StandardError => error
      UI.messagebox('Self test error: ' + error.message.to_s)
    end

    def self.about_text
      text = []
      text << 'Chiisa Path Array v' + VERSION_TEXT
      text << ''
      text << '1. Klik objek (group/component).'
      text << '2. Klik edge sebagai path. Rantai edge tersambung ikut terbaca.'
      text << '3. Atur di dialog (field yang tidak dipakai otomatis mati):'
      text << '   - Bagi rata : kamu isi JUMLAH OBJEK n.'
      text << '                 jarak = panjang path / (n - 1), ujung terisi.'
      text << '   - Jarak tetap: kamu isi JARAK (mm), jumlah objek boleh'
      text << '                 dikosongkan (= semua yang muat) atau diisi.'
      text << '                 Jumlah objek tidak pernah melebihi batas path;'
      text << '                 sisa di ujung dibiarkan kosong.'
      text << ''
      text << 'Saat preview:'
      text << '  M    : ganti mode jarak (bagi rata <-> jarak tetap)'
      text << '  Tab  : sumbu maju X -> Y -> Z'
      text << '  O    : titik tempel origin -> bbox_bottom -> bbox_center'
      text << '  R    : balik arah hadap 180 derajat'
      text << '  +/-  : nilai aktif naik/turun (jumlah objek, atau jarak 10 mm)'
      text << '  Enter/klik : pasang, Esc : batal'
      text << ''
      text << 'Copy diputar mengikuti arah (tangent) path, jadi di tikungan'
      text << 'objek otomatis menghadap arah jalan path.'
      text.join("\n")
    end

    unless file_loaded?(__FILE__)
      require File.join(FOLDER, 'layout.rb')
      require File.join(FOLDER, 'path.rb')
      require File.join(FOLDER, 'dialog.rb')
      require File.join(FOLDER, 'tool.rb')
      require File.join(FOLDER, 'selftest.rb')

      command = UI::Command.new('Path Array') { Chiisa::PathArray.start_tool }
      small = File.join(FOLDER, 'icons', 'patharray24.png')
      large = File.join(FOLDER, 'icons', 'patharray32.png')
      begin
        command.small_icon = small if File.exist?(small)
        command.large_icon = large if File.exist?(large)
      rescue StandardError
        nil
      end
      command.tooltip = 'Array objek sepanjang path: bagi rata (jumlah objek) atau jarak tetap, arah ikut path'
      command.status_bar_text = 'Klik objek, klik path, pilih mode jarak. Objek mengikuti arah path.'
      command.menu_text = 'Path Array'

      toolbar = UI::Toolbar.new('Chiisa Path Array')
      toolbar.add_item(command)
      begin
        toolbar.restore
      rescue StandardError
        nil
      end

      submenu = UI.menu('Extensions').add_submenu('Chiisa Path Array')
      submenu.add_item(command)
      submenu.add_item('Self Test') { Chiisa::PathArray.run_selftest }
      submenu.add_separator
      submenu.add_item('Cara pakai') { UI.messagebox(Chiisa::PathArray.about_text) }

      file_loaded(__FILE__)
    end
  end
end
