# encoding: UTF-8
# Chiisa Path Array - tool dua klik:
#   1. klik objek (group/component)
#   2. klik path (edge; rantai tersambung ikut terbaca)
# lalu isi N atau jarak (tergantung mode), lihat preview, Enter untuk pasang.
#
# Mode jarak:
#   divide  : jarak = panjang path / N  -> N+1 objek, ujung terisi
#   spacing : jarak diisi sendiri       -> jumlah objek dihitung otomatis,
#             sisa di ujung dibiarkan kosong
#
# Tombol saat preview:
#   M          : ganti mode jarak (bagi rata <-> jarak tetap)
#   Tab        : sumbu maju X -> Y -> Z
#   O          : titik tempel origin -> bbox_bottom -> bbox_center
#   R          : balik arah hadap 180 derajat
#   + / -      : nilai aktif naik / turun (N atau jarak 10 mm)
#   Enter/klik : pasang
#   Esc        : batal

module Chiisa
  module PathArray
    class Tool
      PICK_APERTURE = 6
      KEY_TAB       = 9
      KEY_ENTER     = 13
      KEY_PLUS      = [187, 107]
      KEY_MINUS     = [189, 109]
      KEY_O         = 79
      KEY_R         = 82
      KEY_M         = 77
      PREVIEW_LIMIT = 250
      SPACING_STEP_MM = 10.0

      def initialize
        @model = Sketchup.active_model
        @state = :object
        @source = nil
        @polyline = nil
        @plan = nil
        @objects = PathArray.objects_default
        @wanted = PathArray.wanted_default
        @mode = PathArray.mode_pref
        @spacing_mm = PathArray.spacing_default
        @axis = PathArray.axis_pref
        @attach = PathArray.attach_pref
        @flip = false
        @dialog = nil
        @hover = nil
        @mouse_x = 0
        @mouse_y = 0
        @status = ''
      end

      def activate
        @model = Sketchup.active_model
        reset_state
        begin
          @model.selection.clear
        rescue StandardError
          nil
        end
        say('Klik OBJEK yang mau di-array (group/component). Esc = keluar.')
      end

      def deactivate(view)
        close_settings
        @hover = nil
        view.invalidate if view
      end

      def suspend(view)
        view.invalidate if view
      end

      def resume(view)
        view.invalidate if view
      end

      def onCancel(_reason, view)
        if @state == :settings
          close_settings
          cancel_settings
        elsif @state == :object
          say('Dibatalkan. Klik OBJEK untuk mulai.')
        else
          reset_state
          say('Dibatalkan. Klik OBJEK untuk mulai lagi.')
        end
        view.invalidate if view
      rescue StandardError
        nil
      end

      def onSetCursor
        begin
          UI.set_cursor(632)
        rescue StandardError
          nil
        end
      end

      def onKeyDown(key, _keycode, _flags, view)
        code = key.to_i
        if @state == :preview
          if code == KEY_TAB
            cycle_axis
            refresh_plan
            view.invalidate
            return true
          end
          if code == KEY_O
            cycle_attach
            refresh_plan
            view.invalidate
            return true
          end
          if code == KEY_R
            @flip = !@flip
            refresh_plan
            view.invalidate
            return true
          end
          if code == KEY_M
            cycle_mode
            refresh_plan
            view.invalidate
            return true
          end
          if KEY_PLUS.include?(code)
            change_value(1)
            view.invalidate
            return true
          end
          if KEY_MINUS.include?(code)
            change_value(-1)
            view.invalidate
            return true
          end
          if code == KEY_ENTER
            commit(view)
            return true
          end
        end
        false
      end

      def onMouseMove(_flags, x, y, view)
        @mouse_x = x
        @mouse_y = y
        if @state == :object
          hit = hit_instance(x, y, view)
          @hover = hit
          if hit
            say('Objek: ' + describe_instance(hit) + ' - klik untuk pakai.')
          else
            say('Klik OBJEK yang mau di-array (group/component). Esc = keluar.')
          end
        elsif @state == :path
          hit = hit_edge(x, y, view)
          @hover = hit
          if hit
            say('Path: klik edge ini. Rantai edge yang tersambung ikut dibaca.')
          else
            say('Klik EDGE sebagai path. Esc untuk ulang dari awal.')
          end
        else
          @hover = nil
        end
        view.invalidate
      end

      def onLButtonDown(_flags, x, y, view)
        begin
          if @state == :object
            pick_object(x, y, view)
          elsif @state == :path
            pick_path(x, y, view)
          elsif @state == :preview
            commit(view)
          end
        rescue StandardError => error
          report(error)
        end
      end

      def draw(view)
        paint_source(view) if @source
        paint_path(view) if @polyline
        paint_hover(view) if @state != :preview && @hover
        paint_preview(view) if @state == :preview && @plan
        paint_hint(view)
      end

      private

      def reset_state
        @state = :object
        @source = nil
        @polyline = nil
        @plan = nil
        @hover = nil
        @flip = false
      end

      def say(text)
        @status = text
        Sketchup.status_text = text
      end

      def options
        {
          :axis    => @axis,
          :attach  => @attach,
          :flip    => @flip,
          :mode    => @mode,
          :spacing => Layout.mm_to_inch(@spacing_mm),
          :objects => (@mode == 'spacing' ? @wanted : 0)
        }
      end

      def describe_instance(instance)
        name = nil
        begin
          name = instance.name
        rescue StandardError
          name = nil
        end
        name = instance.definition.name if (name.nil? || name.to_s.empty?) &&
                                          instance.respond_to?(:definition)
        name = '(tanpa nama)' if name.nil? || name.to_s.empty?
        name.to_s
      end

      # ---- pemilihan objek ------------------------------------------------

      def instance_from_path(path_list, leaf)
        list = path_list || []
        index = 0
        while index < list.length
          entity = list[index]
          return entity if PathArray.instance?(entity)
          index += 1
        end
        return leaf if PathArray.instance?(leaf)
        nil
      end

      def hit_instance(x, y, view)
        picker = view.pick_helper
        picker.do_pick(x, y, PICK_APERTURE)
        count = picker.count
        return nil if count <= 0
        best = nil
        best_rank = nil
        index = 0
        while index < count
          leaf = safe_leaf(picker, index)
          path_list = safe_path(picker, index)
          candidate = instance_from_path(path_list, leaf)
          if candidate
            rank = in_active_context?(candidate) ? 0 : 1
            if best_rank.nil? || rank < best_rank
              best = candidate
              best_rank = rank
            end
          end
          index += 1
        end
        best
      end

      # Objek harus ada langsung di konteks yang sedang dibuka, supaya
      # koordinat path (ruang konteks) dan transformasi objek satu ruang.
      def in_active_context?(instance)
        return false if instance.nil?
        begin
          @model.active_entities.include?(instance)
        rescue StandardError
          false
        end
      end

      def pick_object(x, y, view)
        instance = hit_instance(x, y, view)
        if instance.nil?
          UI.beep
          say('Tidak ada group/component di bawah kursor. Klik badan objeknya.')
          return
        end
        unless in_active_context?(instance)
          UI.beep
          say('Objek ini ada di dalam group/component lain. Buka (Edit) group itu ' \
              'dulu, atau klik objek yang ada di konteks ini.')
          return
        end
        @source = instance
        @state = :path
        @hover = nil
        say('Objek OK: ' + describe_instance(instance) + '. Sekarang klik EDGE sebagai path.')
        view.invalidate
      end

      # ---- pemilihan path -------------------------------------------------

      # Transformasi edge -> ruang konteks yang sedang digambar.
      # Dihitung dari instance path (bukan PickHelper#transformation_at)
      # supaya tidak ambigu saat mengedit di dalam group.
      def context_transform(path_list)
        tr = Geom::Transformation.new
        list = path_list || []
        list.each do |entity|
          next unless entity.respond_to?(:transformation)
          tr = tr * entity.transformation
        end
        tr
      end

      def hit_edge(x, y, view)
        picker = view.pick_helper
        picker.do_pick(x, y, PICK_APERTURE)
        count = picker.count
        return nil if count <= 0
        best = nil
        best_rank = nil
        index = 0
        while index < count
          leaf = safe_leaf(picker, index)
          if leaf.is_a?(Sketchup::Edge)
            path_list = safe_path(picker, index)
            rank = path_list.nil? || path_list.empty? ? 0 : 1
            if best_rank.nil? || rank < best_rank
              best = { :edge => leaf, :path => path_list }
              best_rank = rank
            end
          end
          index += 1
        end
        best
      end

      def pick_path(x, y, view)
        hit = hit_edge(x, y, view)
        if hit.nil?
          UI.beep
          say('Tidak ada edge di bawah kursor. Klik garis path-nya (bukan face).')
          return
        end
        tr = context_transform(hit[:path])
        polyline = PathBuilder.polyline_from_edge(hit[:edge], tr)
        if polyline.nil? || polyline.total.to_f <= 1.0e-6
          UI.beep
          say('Path tidak terbaca (terlalu pendek atau rantainya terputus).')
          return
        end
        @polyline = polyline
        @hover = nil
        open_settings
        view.invalidate
      end

      # ---- parameter -----------------------------------------------------

      ATTACH_LABELS = {
        'origin'      => 'Origin group',
        'bbox_bottom' => 'Alas bbox',
        'bbox_center' => 'Tengah bbox'
      }.freeze

      MODE_LABELS = {
        'divide'  => 'Bagi rata (panjang path / N)',
        'spacing' => 'Jarak tetap (ketik sendiri)'
      }.freeze

      def attach_label(key = @attach)
        ATTACH_LABELS[key] || ATTACH_LABELS['origin']
      end

      def mode_label(key = @mode)
        MODE_LABELS[Layout.mode_key(key)]
      end

      def mode_from_label(text)
        raw = text.to_s.strip
        return @mode if raw.empty?
        return Layout.mode_key(raw) if MODE_KEYS.include?(raw.downcase)
        MODE_LABELS.each do |key, label|
          return key if label.downcase == raw.downcase
        end
        @mode
      end

      def spacing_mm_text
        @spacing_mm.to_f.round(2).to_s
      end

      # Jumlah objek yang akan dibuat dengan setelan sekarang.
      def expected_count
        return 1 if @polyline.nil?
        if @mode == 'spacing'
          step = Layout.mm_to_inch(@spacing_mm)
          maks = Layout.count_by_spacing(@polyline, step)
          return maks if @wanted < 1
          return @wanted < maks ? @wanted : maks
        end
        @objects < 1 ? 1 : @objects
      end

      def attach_from_label(text)
        raw = text.to_s.strip
        return @attach if raw.empty?
        return Layout.attach_key(raw) if ATTACH_KEYS.include?(raw.downcase)
        ATTACH_LABELS.each do |key, label|
          return key if label.downcase == raw.downcase
        end
        @attach
      end

      # ---- dialog setelan ------------------------------------------------

      def settings_values
        {
          :mode       => @mode,
          :objects    => @objects,
          :wanted     => @wanted,
          :spacing_mm => @spacing_mm,
          :axis       => @axis,
          :attach     => @attach,
          :path_mm    => @polyline.nil? ? 0.0 : PathArray.mm(@polyline.total)
        }
      end

      def open_settings
        close_settings
        @state = :settings
        say('Atur mode jarak di dialog, lalu klik Preview.')
        if SettingsDialog.available?
          @dialog = SettingsDialog.new(settings_values)
          @dialog.show do |data|
            @dialog = nil
            if data.nil?
              cancel_settings
            else
              apply_settings(data)
            end
          end
        else
          fallback_settings
        end
      end

      def close_settings
        dialog = @dialog
        @dialog = nil
        return if dialog.nil?
        dialog.close
      end

      def cancel_settings
        @polyline = nil
        reset_state
        say('Dibatalkan. Klik OBJEK untuk mulai lagi.')
        invalidate_view
      end

      # Data dari dialog (string key, hasil JSON) atau Hash dari dialog
      # cadangan. Nilai di luar batas dipaksa masuk akal di sini.
      def apply_settings(data)
        if data.nil?
          cancel_settings
          return
        end
        @mode = Layout.mode_key(data['mode'])

        objects = data['objects'].to_i
        objects = 1 if objects < 1
        @objects = objects

        spacing = data['spacing'].to_f
        spacing = @spacing_mm if spacing <= 0.0
        @spacing_mm = spacing

        wanted = data['wanted'].to_i
        @wanted = wanted < 1 ? 0 : wanted

        @axis = Layout.axis_key(data['axis'])
        @attach = Layout.attach_key(data['attach'])

        PathArray.set_pref('mode', @mode)
        PathArray.set_pref('objects', @objects)
        PathArray.set_pref('wanted', @wanted)
        PathArray.set_pref('spacing', @spacing_mm)
        PathArray.set_pref('axis', @axis)
        PathArray.set_pref('attach', @attach)

        total = expected_count
        if total > 5000
          UI.messagebox('Kebanyakan: ' + total.to_s + ' objek. Perbesar jarak ' +
                        'atau kurangi jumlah objeknya.', MB_OK)
          @polyline = nil
          reset_state
          say('Dibatalkan: ' + total.to_s + ' objek terlalu banyak.')
          invalidate_view
          return
        end

        @state = :preview
        refresh_plan
        if @plan.nil?
          UI.beep
          say('Gagal menghitung array. Coba path lain.')
          @state = :path
          @polyline = nil
          invalidate_view
          return
        end
        say('Preview siap. M mode, Tab sumbu, O tempel, R balik, +/- nilai, ' \
            'Enter = pasang.')
        invalidate_view
      end

      # Cadangan kalau UI::HtmlDialog tidak ada: inputbox native. Semua field
      # tampil, tapi hanya yang relevan dengan mode dipakai.
      def fallback_settings
        values = settings_values
        prompts = [
          'Mode jarak:',
          'Jumlah objek (mode bagi rata):',
          'Jarak antar objek mm (mode jarak tetap):',
          'Jumlah objek (mode jarak tetap, kosong = semua):',
          'Sumbu maju objek (mengikuti path):',
          'Titik tempel objek ke path:'
        ]
        defaults = [
          mode_label, values[:objects].to_s, spacing_mm_text,
          (@wanted < 1 ? '' : @wanted.to_s), @axis, attach_label
        ]
        list = [
          MODE_LABELS['divide'] + '|' + MODE_LABELS['spacing'],
          '', '', '',
          AXIS_KEYS.join('|'),
          ATTACH_LABELS['origin'] + '|' + ATTACH_LABELS['bbox_bottom'] + '|' +
            ATTACH_LABELS['bbox_center']
        ]
        input = nil
        begin
          input = UI.inputbox(prompts, defaults, list, 'Chiisa Path Array')
        rescue StandardError
          input = false
        end
        if input == false || input.nil?
          cancel_settings
          return
        end
        wanted_text = input[3].to_s.gsub(',', '.').to_f.round
        apply_settings(
          'mode'    => mode_from_label(input[0]),
          'objects' => input[1].to_s.gsub(',', '.').to_f.round,
          'spacing' => input[2].to_s.gsub(',', '.').to_f,
          'wanted'  => wanted_text,
          'axis'    => Layout.axis_key(input[4]),
          'attach'  => attach_from_label(input[5])
        )
      end

      def invalidate_view
        view = nil
        begin
          view = Sketchup.active_model.active_view
        rescue StandardError
          view = nil
        end
        begin
          view.invalidate if view
        rescue StandardError
          nil
        end
      end

      def cycle_axis
        index = AXIS_KEYS.index(@axis)
        index = -1 if index.nil?
        @axis = AXIS_KEYS[(index + 1) % AXIS_KEYS.length]
        PathArray.set_pref('axis', @axis)
      end

      def cycle_attach
        index = ATTACH_KEYS.index(@attach)
        index = -1 if index.nil?
        @attach = ATTACH_KEYS[(index + 1) % ATTACH_KEYS.length]
        PathArray.set_pref('attach', @attach)
      end

      def change_value(delta)
        if @mode == 'spacing'
          value = (@spacing_mm + delta * SPACING_STEP_MM).round(2)
          value = SPACING_STEP_MM if value < SPACING_STEP_MM
          return if (value - @spacing_mm).abs < 1.0e-9
          @spacing_mm = value
          PathArray.set_pref('spacing', @spacing_mm)
        else
          value = @objects + delta
          value = 1 if value < 1
          return if value == @objects
          @objects = value
          PathArray.set_pref('objects', @objects)
        end
        refresh_plan
      end

      def cycle_mode
        @mode = (@mode == 'spacing') ? 'divide' : 'spacing'
        PathArray.set_pref('mode', @mode)
      end

      def refresh_plan
        @plan = nil
        return if @source.nil? || @polyline.nil?
        @plan = Layout.plan(@source, @polyline, @objects, options)
      rescue StandardError => error
        @plan = nil
        report(error)
      end

      # ---- eksekusi ------------------------------------------------------

      def commit(view)
        if @source.nil? || @polyline.nil?
          reset_state
          return
        end
        result = nil
        begin
          result = Apply.run(@source, @polyline, @objects, options)
        rescue StandardError => error
          report(error)
          return
        end
        if result.nil?
          UI.beep
          say('Array gagal: tidak ada stasiun yang valid.')
          return
        end
        plan = result[:plan]
        total = plan[:objects].to_i > 0 ? plan[:objects].to_i : plan[:stations].length
        text = 'Beres: ' + total.to_s + ' objek, jarak ' +
               PathArray.mm_text(plan[:spacing]) + ' mm, panjang path ' +
               PathArray.mm_text(plan[:total]) + ' mm'
        if plan[:leftover].to_f > 1.0e-6
          text = text + ' (sisa ' + PathArray.mm_text(plan[:leftover]) + ' mm di ujung)'
        end
        text = text +
               (plan[:planar] ? '' : ' (path 3D)') +
               (plan[:skipped] > 0 ? ', ' + plan[:skipped].to_s + ' dilewati' : '')
        say(text + '. Klik OBJEK untuk array lagi, Esc keluar.')
        begin
          puts '[Chiisa Path Array] ' + text
        rescue StandardError
          nil
        end
        reset_state
        @state = :object
        view.invalidate
      end

      # ---- gambar --------------------------------------------------------

      def paint_source(view)
        box = nil
        begin
          box = @source.bounds
        rescue StandardError
          box = nil
        end
        return if box.nil?
        paint_box(view, Geom::Transformation.new, box, [255, 150, 0], 2)
      rescue StandardError
        nil
      end

      def paint_hover(view)
        return if @hover.nil?
        if @hover.is_a?(Hash)
          edge = @hover[:edge]
          return if edge.nil?
          view.drawing_color = [0, 170, 255]
          view.line_width = 3
          view.line_stipple = ''
          view.draw(GL_LINES, [edge.start.position, edge.end.position])
        end
      rescue StandardError
        nil
      end

      def paint_path(view)
        points = @polyline.points
        return if points.nil? || points.length < 2
        segments = []
        index = 0
        while index < points.length - 1
          segments << points[index]
          segments << points[index + 1]
          index += 1
        end
        view.drawing_color = [0, 140, 255]
        view.line_width = 3
        view.line_stipple = ''
        view.draw(GL_LINES, segments)
      rescue StandardError
        nil
      end

      def paint_preview(view)
        entries = @plan[:stations]
        return if entries.nil? || entries.empty?
        box = nil
        begin
          box = @source.bounds
        rescue StandardError
          box = nil
        end
        limit = entries.length > PREVIEW_LIMIT ? PREVIEW_LIMIT : entries.length
        if box
          corners = box_corners(box)
          pairs = BOX_EDGES
          index = 0
          view.drawing_color = [0, 190, 90]
          view.line_width = 1
          view.line_stipple = ''
          while index < limit
            delta = entries[index][:delta]
            moved = []
            corners.each { |corner| moved << (delta * corner) }
            segments = []
            pairs.each do |pair|
              segments << moved[pair[0]]
              segments << moved[pair[1]]
            end
            view.draw(GL_LINES, segments)
            index += 1
          end
        end
        # titik tempel + panah arah
        marks = []
        index = 0
        while index < limit
          point = entries[index][:point]
          tangent = entries[index][:tangent]
          size = mark_size(view, point)
          marks << point
          tip = Geom::Point3d.new(
            point.x + tangent.x * size * 3.0,
            point.y + tangent.y * size * 3.0,
            point.z + tangent.z * size * 3.0
          )
          marks << tip
          index += 1
        end
        view.drawing_color = [255, 120, 0]
        view.line_width = 2
        view.draw(GL_LINES, marks) if marks.length >= 2
      rescue StandardError
        nil
      end

      def mark_size(view, point)
        size = view.pixels_to_model(6, point).to_f
        size = 0.05 if size <= 0.0
        size = 0.5 if size > 0.5
        size
      rescue StandardError
        0.05
      end

      BOX_EDGES = [
        [0, 4], [1, 5], [2, 6], [3, 7],
        [0, 2], [1, 3], [4, 6], [5, 7],
        [0, 1], [2, 3], [4, 5], [6, 7]
      ]

      def box_corners(box)
        corners = []
        xs = [box.min.x, box.max.x]
        ys = [box.min.y, box.max.y]
        zs = [box.min.z, box.max.z]
        xs.each do |x|
          ys.each do |y|
            zs.each do |z|
              corners << Geom::Point3d.new(x, y, z)
            end
          end
        end
        corners
      end

      def paint_box(view, transform, box, color, width)
        corners = box_corners(box)
        moved = []
        corners.each { |corner| moved << (transform * corner) }
        segments = []
        BOX_EDGES.each do |pair|
          segments << moved[pair[0]]
          segments << moved[pair[1]]
        end
        view.drawing_color = color
        view.line_width = width
        view.line_stipple = ''
        view.draw(GL_LINES, segments)
      end

      def paint_hint(view)
        return if @state == :object
        text = nil
        if @state == :path
          text = 'klik edge path'
        elsif @state == :preview && @plan
          jumlah = @plan[:objects].to_i > 0 ? @plan[:objects].to_i : @plan[:stations].length
          if @plan[:mode] == 'spacing'
            text = 'jarak tetap ' + PathArray.mm_text(@plan[:spacing]) + ' mm -> ' +
                   jumlah.to_s + ' objek'
            if @plan[:leftover].to_f > 1.0e-6
              text = text + '  sisa ' + PathArray.mm_text(@plan[:leftover]) + ' mm'
            end
            if @plan[:capped]
              text = text + '  (dipotong, maks ' + @plan[:max_objects].to_i.to_s + ')'
            end
          else
            text = jumlah.to_s + ' objek  jarak ' +
                   PathArray.mm_text(@plan[:spacing]) + ' mm'
          end
          text = text + '  sumbu ' + @axis + '  ' + attach_label +
                 (@flip ? '  dibalik' : '')
        end
        return if text.nil?
        point = Geom::Point3d.new(@mouse_x + 14, @mouse_y + 14, 0)
        view.draw_text(point, text)
      rescue StandardError
        nil
      end

      # label titik tempel dipakai di dialog (ATTACH_LABELS) dan hint preview.

      # ---- utilitas ------------------------------------------------------

      def safe_leaf(picker, index)
        picker.leaf_at(index)
      rescue StandardError
        nil
      end

      def safe_path(picker, index)
        picker.path_at(index) || []
      rescue StandardError
        []
      end

      def report(error)
        message = error.message.to_s
        trace = (error.backtrace || []).join("\n")
        say('ERROR: ' + message)
        begin
          puts '[Chiisa Path Array] ' + error.class.to_s + ': ' + message
          puts trace
        rescue StandardError
          nil
        end
        begin
          File.open(File.join(ENV['TEMP'] || '.', 'chiisa_patharray_error.log'), 'a') do |file|
            file.puts '--- ' + Time.now.to_s
            file.puts error.class.to_s + ': ' + message
            file.puts trace
          end
        rescue StandardError
          nil
        end
        begin
          UI.messagebox('Path Array error: ' + message + "\n\n" +
                        (error.backtrace || []).first(3).join("\n"))
        rescue StandardError
          nil
        end
      end
    end
  end
end
