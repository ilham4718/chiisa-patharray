# encoding: UTF-8
# Chiisa Path Array - Self Test.
# Menguji matematika (tanpa geometri) lalu geometri sungguhan di model:
# path lurus 2 edge, path busur 90 derajat, dan titik tempel bbox.
# Semua geometri uji dibuat di dalam satu operasi lalu dihapus lagi,
# jadi model user kembali bersih (satu entri undo tambahan).

module Chiisa
  module PathArray
    module Selftest
      module_function

      TOL = 1.0e-6

      def run
        @lines = []
        @failed = 0
        math_tests
        model_tests
        text = @lines.join("\n")
        write_log(text)
        begin
          puts '[Chiisa Path Array] Self Test'
          puts text
        rescue StandardError
          nil
        end
        UI.messagebox('Chiisa Path Array Self Test' + "\n\n" + text)
        text
      end

      def check(name, condition, data = nil)
        status = condition ? 'PASS' : 'FAIL'
        @failed += 1 unless condition
        line = status + '  ' + name
        line = line + '  [' + data.to_s + ']' unless data.nil?
        @lines << line
        line
      end

      def write_log(text)
        path = File.join(ENV['TEMP'] || '.', 'chiisa_patharray_selftest.log')
        File.open(path, 'w') do |file|
          file.puts '--- ' + Time.now.to_s
          file.puts text
        end
      rescue StandardError
        nil
      end

      def pt(x, y, z)
        Geom::Point3d.new(x.to_f, y.to_f, z.to_f)
      end

      def fake_polyline(points)
        lengths = []
        index = 0
        while index < points.length - 1
          lengths << Vec.distance(points[index], points[index + 1])
          index += 1
        end
        Polyline.new(points, lengths, Polyline.detect_normal(points))
      end

      def dir_dot(transform, axis_vector, expected)
        origin = transform * Geom::Point3d.new(0, 0, 0)
        tip = transform * Geom::Point3d.new(axis_vector.x, axis_vector.y, axis_vector.z)
        direction = Vec.unit(Vec.delta(origin, tip))
        return 0.0 if direction.nil?
        unit_expected = Vec.unit(expected)
        return 0.0 if unit_expected.nil?
        direction.x * unit_expected.x + direction.y * unit_expected.y +
          direction.z * unit_expected.z
      end

      # Vektor hasil transformasi (belum dinormalisasi), jadi panjangnya bisa
      # diperiksa untuk memastikan transformasi tidak men-scale.
      def mapped_vector(transform, vector)
        return nil if transform.nil? || vector.nil?
        origin = transform * Geom::Point3d.new(0, 0, 0)
        tip = transform * Geom::Point3d.new(vector.x.to_f, vector.y.to_f,
                                            vector.z.to_f)
        Vec.delta(origin, tip)
      end

      def vector_length(vector)
        return 0.0 if vector.nil?
        Math.sqrt(vector.x.to_f * vector.x.to_f + vector.y.to_f * vector.y.to_f +
                  vector.z.to_f * vector.z.to_f)
      end

      def vector_dot(a, b)
        return 0.0 if a.nil? || b.nil?
        a.x.to_f * b.x.to_f + a.y.to_f * b.y.to_f + a.z.to_f * b.z.to_f
      end

      # ---------------------------------------------------------------- math

      def math_tests
        @lines << '--- matematika ---'

        check('unit vektor nol ditolak', Vec.unit(Geom::Vector3d.new(0, 0, 0)).nil?)

        straight = fake_polyline([pt(0, 0, 0), pt(20, 0, 0)])
        check('panjang polyline lurus = 20 in',
                        (straight.total.to_f - 20.0).abs < TOL,
                        straight.total.to_f.round(6))

        # Mode bagi rata sekarang memakai JUMLAH OBJEK, bukan N pembagi.
        list = Layout.stations_even(straight, 5)
        check('jumlah objek 5 -> 5 stasiun', list.length == 5, list.length)
        check('jarak = L/(n-1) = 5 in',
                        ((list[1][:point].x - list[0][:point].x) - 5.0).abs < TOL,
                        PathArray.mm_text(5.0) + ' mm')
        check('objek terakhir tepat di ujung path',
                        (list[list.length - 1][:point].x - 20.0).abs < TOL,
                        list[list.length - 1][:point].x.round(6))
        one = Layout.stations_even(straight, 1)
        check('jumlah objek 1 -> 1 stasiun di awal',
                        one.length == 1 && one[0][:point].x.abs < TOL, one.length)
        check('jumlah objek 0 dipaksa jadi 1', Layout.stations_even(straight, 0).length == 1)

        # ---- mode jarak tetap (spacing) ----
        per_five = Layout.stations_by_spacing(straight, 5.0)
        check('jarak 5 in -> 5 objek', per_five.length == 5, per_five.length)
        check('jarak 5 in: objek terakhir di ujung (20 in)',
                        !per_five.empty? && (per_five[per_five.length - 1][:point].x - 20.0).abs < TOL,
                        per_five.empty? ? 'kosong' : per_five[per_five.length - 1][:point].x.round(6))

        per_six = Layout.stations_by_spacing(straight, 6.0)
        sisa_six = Layout.leftover_by_spacing(straight, 6.0)
        check('jarak 6 in -> 4 objek (bukan 5)', per_six.length == 4, per_six.length)
        check('jarak 6 in: sisa 2 in di ujung',
                        (sisa_six - 2.0).abs < TOL, PathArray.mm_text(sisa_six) + ' mm')

        per_big = Layout.stations_by_spacing(straight, 25.0)
        check('jarak > panjang path -> 1 objek', per_big.length == 1, per_big.length)

        # L/d = 3 pas: tanpa epsilon bisa dibulatkan jadi 2 -> kehilangan ujung
        per_third = Layout.stations_by_spacing(straight, 20.0 / 3.0)
        check('epsilon: L/d bulat -> tetap 4 objek', per_third.length == 4,
                        per_third.length)

        check('count_by_spacing konsisten dengan stations_by_spacing',
                        Layout.count_by_spacing(straight, 6.0) == per_six.length,
                        Layout.count_by_spacing(straight, 6.0))
        check('mode_key: sampah -> divide', Layout.mode_key('apa saja') == 'divide',
                        Layout.mode_key('apa saja'))
        check('mm_to_inch 25.4 mm -> 1 in', (Layout.mm_to_inch(25.4) - 1.0).abs < TOL,
                        Layout.mm_to_inch(25.4))

        corner = fake_polyline([pt(0, 0, 0), pt(10, 0, 0), pt(10, 10, 0)])
        check('polyline bersudut total = 20 in',
                        (corner.total.to_f - 20.0).abs < TOL,
                        corner.total.to_f.round(6))
        corner_list = Layout.stations_even(corner, 5)
        expected = [[0, 0], [5, 0], [10, 0], [10, 5], [10, 10]]
        worst = 0.0
        index = 0
        while index < corner_list.length && index < expected.length
          point = corner_list[index][:point]
          dx = (point.x - expected[index][0]).abs
          dy = (point.y - expected[index][1]).abs
          worst = dx if dx > worst
          worst = dy if dy > worst
          index += 1
        end
        check('stasiun mengikuti tikungan (5 objek)', worst < TOL, 'selisih ' + PathArray.mm_text(worst) + ' mm')

        t_start = Vec.unit(straight.tangent_at(2.0))
        t_end = Vec.unit(straight.tangent_at(18.0))
        check('tangent awal & akhir lurus = +X',
                        !t_start.nil? && !t_end.nil? &&
                        (t_start.x - 1.0).abs < TOL && (t_end.x - 1.0).abs < TOL)

        corner_t0 = Vec.unit(corner.tangent_at(0.0))
        corner_t1 = Vec.unit(corner.tangent_at(20.0))
        check('tangent di tikungan berubah arah',
                        !corner_t0.nil? && !corner_t1.nil? &&
                        (corner_t0.x - 1.0).abs < 0.01 && (corner_t1.y - 1.0).abs < 0.01,
                        'awal ' + corner_t0.x.round(3).to_s + '/y ' + corner_t0.y.round(3).to_s +
                        ' akhir x ' + corner_t1.x.round(3).to_s + '/y ' + corner_t1.y.round(3).to_s)

        planar = Polyline.detect_normal([pt(0, 0, 0), pt(10, 0, 0), pt(10, 10, 0)])
        check('path planar terdeteksi', !planar.nil? && (planar.z.abs - 1.0).abs < 1.0e-6,
                        planar.nil? ? 'nil' : planar.to_a.inspect)

        # CATATAN: 3 titik SELALU planar (bidangnya ditentukan oleh 3 titik itu
        # sendiri), jadi uji "tidak planar" wajib minimal 4 titik.
        flat4 = Polyline.detect_normal([pt(0, 0, 0), pt(10, 0, 0), pt(10, 10, 0),
                                        pt(20, 10, 0)])
        check('path datar 4 titik tetap planar', !flat4.nil? && flat4.z.abs > 0.9999,
                        flat4.nil? ? 'nil' : flat4.to_a.inspect)
        wobbly = Polyline.detect_normal([pt(0, 0, 0), pt(10, 0, 0), pt(10, 10, 0),
                                         pt(20, 10, 5)])
        check('path 3D (4 titik) tidak dianggap planar', wobbly.nil?,
                        wobbly.nil? ? 'nil' : 'normal ' + wobbly.to_a.inspect)
        slight = Polyline.detect_normal([pt(0, 0, 0), pt(10, 0, 0), pt(10, 10, 0),
                                         pt(20, 10, 0.01)])
        check('simpangan < 0.5 mm masih dianggap planar', !slight.nil?,
                        slight.nil? ? 'nil' : 'normal ' + slight.to_a.inspect)

        rotation = Vec.planar_rotation(Geom::Vector3d.new(1, 0, 0),
                                      Geom::Vector3d.new(0, 1, 0),
                                      Geom::Vector3d.new(0, 0, 1))
        check('rotasi planar 90 derajat arah benar',
                        !rotation.nil? &&
                        dir_dot(rotation, Geom::Vector3d.new(1, 0, 0), Geom::Vector3d.new(0, 1, 0)) > 0.9999,
                        rotation.nil? ? 'nil' : dir_dot(rotation, Geom::Vector3d.new(1, 0, 0), Geom::Vector3d.new(0, 1, 0)).round(6))

        opposite = Vec.minimal_rotation(Geom::Vector3d.new(0, 0, 1),
                                        Geom::Vector3d.new(0, 0, -1))
        # minimal_rotation memetakan 'from' -> 'to', jadi hasilnya harus SEARAH
        # dengan target (dot mendekati +1), bukan berlawanan.
        opposite_dot = opposite.nil? ? 0.0 :
                       dir_dot(opposite, Geom::Vector3d.new(0, 0, 1),
                               Geom::Vector3d.new(0, 0, -1))
        check('rotasi 180 derajat memetakan Z -> -Z', !opposite.nil? && opposite_dot > 0.9999,
                        'dot ' + opposite_dot.round(6).to_s)
        # Sumbu putar untuk kasus 180 derajat dipilih otomatis (tegak lurus Z),
        # jadi X dan Y bisa tertukar perannya. Yang WAJIB benar: hasilnya
        # rotasi murni - panjang tetap 1 dan ketiga sumbu tetap saling tegak
        # lurus (tidak ada scale/skew).
        x_axis = mapped_vector(opposite, Geom::Vector3d.new(1, 0, 0))
        y_axis = mapped_vector(opposite, Geom::Vector3d.new(0, 1, 0))
        z_axis = mapped_vector(opposite, Geom::Vector3d.new(0, 0, 1))
        lengths = [vector_length(x_axis), vector_length(y_axis), vector_length(z_axis)]
        worst_length = 0.0
        lengths.each do |value|
          delta = (value - 1.0).abs
          worst_length = delta if delta > worst_length
        end
        worst_ortho = 0.0
        [[x_axis, y_axis], [x_axis, z_axis], [y_axis, z_axis]].each do |pair|
          dot = vector_dot(pair[0], pair[1])
          worst_ortho = dot.abs if dot.abs > worst_ortho
        end
        check('rotasi 180 derajat rotasi murni (tanpa scale/skew)',
                        !opposite.nil? && worst_length < 1.0e-6 && worst_ortho < 1.0e-6,
                        'panjang ' + lengths.map { |v| v.round(6) }.inspect +
                        ', dot antar sumbu maks ' + worst_ortho.round(9).to_s)
      end

      # ------------------------------------------------------------- model

      def model_tests
        @lines << '--- geometri di model ---'
        model = Sketchup.active_model
        top = model.active_entities
        before = {}
        top.each { |entity| before[entity.entityID] = true }
        before_count = top.length
        model.start_operation('Chiisa: Path Array Self Test', true)
        sandbox = nil
        begin
          # Geometri uji dibuat di dalam group sendiri supaya TIDAK bisa
          # nyambung ke geometri user (dulu path uji bisa menyambung ke edge
          # user, sehingga panjang & sifat planar berubah-ubah).
          sandbox = top.add_group
          work = sandbox.entities
          straight_case(work)
          spacing_case(work)
          arc_case(work)
          attach_case(work)
        rescue StandardError => error
          check('uji runtime tidak meledak', false,
                error.class.to_s + ': ' + error.message.to_s)
        ensure
          # Bersih-bersih eksplisit: abort_operation tidak menjamin membatalkan
          # operasi bersarang (Apply.run memakai operasi sendiri).
          begin
            leftovers = []
            top.each do |entity|
              next if before[entity.entityID]
              leftovers << entity
            end
            leftovers.each do |entity|
              begin
                entity.erase! if entity.valid?
              rescue StandardError
                nil
              end
            end
          rescue StandardError
            nil
          end
          begin
            model.commit_operation
          rescue StandardError
            nil
          end
        end
        after_count = Sketchup.active_model.active_entities.length
        check('model bersih lagi setelah self test', after_count == before_count,
              'sebelum ' + before_count.to_s + ' / sesudah ' + after_count.to_s)
      end

      def build_box(entities)
        group = entities.add_group
        face = group.entities.add_face(pt(0, 0, 0), pt(1, 0, 0), pt(1, 1, 0), pt(0, 1, 0))
        if face
          begin
            face.pushpull(1.0)
          rescue StandardError
            nil
          end
        end
        group
      end

      def build_straight_path(entities)
        first = entities.add_line(pt(5, 0, 0), pt(5, 5, 0))
        entities.add_line(pt(5, 5, 0), pt(5, 10, 0))
        first
      end

      def straight_case(entities)
        group = build_box(entities)
        edge = build_straight_path(entities)
        polyline = PathBuilder.polyline_from_edge(edge, Geom::Transformation.new)
        check('path lurus 2 edge terbaca', !polyline.nil? &&
              (polyline.total.to_f - 10.0).abs < 1.0e-6,
              polyline.nil? ? 'nil' : PathArray.mm_text(polyline.total) + ' mm')
        return if polyline.nil?

        options = { :axis => 'Z', :attach => 'origin', :flip => false }

        # cek flip sebelum objek dipindah
        flipped = Layout.plan(group, polyline, 5, { :axis => 'Z', :attach => 'origin', :flip => true })
        if flipped
          dot = dir_dot(flipped[:stations][0][:delta] * group.transformation,
                        Geom::Vector3d.new(0, 0, 1), Geom::Vector3d.new(0, -1, 0))
          check('tombol R membalik arah hadap', dot > 0.99, 'dot ' + dot.round(6).to_s)
        else
          check('tombol R membalik arah hadap', false, 'plan nil')
        end

        result = Apply.run(group, polyline, 5, options)
        if result.nil?
          check('array lurus berjalan', false, 'Apply.run nil')
          return
        end
        check('array lurus: 5 objek (4 copy + 1 sumber)', result[:created].length == 4,
              'copy ' + result[:created].length.to_s)
        # Path lurus 2 edge itu kolinear: tidak ada bidang unik, jadi normal
        # bidang memang nil dan planar = false. Bukan bug - rotasi antar
        # stasiun di path lurus = identitas. Yang menguji bidang unik adalah
        # arc_case di bawah.
        check('path lurus kolinear: tanpa bidang unik (planar = false)',
              result[:plan][:planar] == false,
              result[:plan][:planar].inspect)

        instances = [group]
        instances.concat(result[:created])
        expected = [[5, 0], [5, 2.5], [5, 5], [5, 7.5], [5, 10]]
        worst = 0.0
        index = 0
        while index < instances.length && index < expected.length
          origin = instances[index].transformation.origin
          dx = (origin.x - expected[index][0]).abs
          dy = (origin.y - expected[index][1]).abs
          dz = origin.z.abs
          worst = dx if dx > worst
          worst = dy if dy > worst
          worst = dz if dz > worst
          index += 1
        end
        check('posisi tiap objek = s = i * (L/N)', worst < 1.0e-6,
              'selisih ' + PathArray.mm_text(worst) + ' mm')

        lowest = 1.0
        instances.each do |instance|
          dot = dir_dot(instance.transformation, Geom::Vector3d.new(0, 0, 1),
                        Geom::Vector3d.new(0, 1, 0))
          lowest = dot if dot < lowest
        end
        check('sumbu Z objek mengikuti arah path (+Y)', lowest > 0.9999,
              'dot min ' + lowest.round(6).to_s)
      end

      # Mode jarak tetap: 3 objek di 0 / 4 / 8 in pada path 10 in,
      # sisa 2 in di ujung dibiarkan kosong.
      def spacing_case(entities)
        group = build_box(entities)
        edge = build_straight_path(entities)
        polyline = PathBuilder.polyline_from_edge(edge, Geom::Transformation.new)
        if polyline.nil?
          check('mode jarak: path terbaca', false, 'polyline nil')
          return
        end
        options = { :axis => 'Z', :attach => 'origin', :flip => false,
                    :mode => 'spacing', :spacing => 4.0 }
        result = Apply.run(group, polyline, 1, options)
        if result.nil?
          check('mode jarak: array berjalan', false, 'Apply.run nil')
          return
        end
        instances = [group]
        instances.concat(result[:created])
        check('mode jarak 4 in -> 3 objek', instances.length == 3, instances.length)
        expected = [0.0, 4.0, 8.0]
        worst = 0.0
        index = 0
        while index < instances.length && index < expected.length
          origin = instances[index].transformation.origin
          dx = (origin.x - 5.0).abs
          dy = (origin.y - expected[index]).abs
          worst = dx if dx > worst
          worst = dy if dy > worst
          index += 1
        end
        check('mode jarak: posisi 0 / 4 / 8 in di path', worst < 1.0e-6,
              'selisih ' + PathArray.mm_text(worst) + ' mm')
        check('mode jarak: sisa 2 in dilaporkan',
              result[:plan][:mode] == 'spacing' &&
              (result[:plan][:leftover] - 2.0).abs < 1.0e-6,
              'sisa ' + PathArray.mm_text(result[:plan][:leftover]) + ' mm')

        # Minta 10 objek, tapi path 10 in / 4 in cuma muat 3 -> dipotong.
        capped_options = { :axis => 'Z', :attach => 'origin', :flip => false,
                           :mode => 'spacing', :spacing => 4.0, :objects => 10 }
        capped = Layout.plan(group, polyline, 10, capped_options)
        check('minta 10 objek dipotong ke batas path (3)',
              !capped.nil? && capped[:objects] == 3 && capped[:capped] == true,
              capped.nil? ? 'nil' : capped[:objects].to_s + ' objek, capped ' +
                            capped[:capped].to_s)
        check('permintaan asli tetap tercatat (10)',
              !capped.nil? && capped[:requested] == 10,
              capped.nil? ? 'nil' : capped[:requested].to_s)

        # Minta 2 objek (di bawah batas) -> 2 objek saja, tidak sampai ujung.
        short = Layout.plan(group, polyline, 2, { :axis => 'Z', :attach => 'origin',
                                                  :flip => false, :mode => 'spacing',
                                                  :spacing => 4.0, :objects => 2 })
        check('minta 2 objek -> berhenti di 2 objek (0 dan 4 in)',
              !short.nil? && short[:objects] == 2 && short[:capped] == false &&
              (short[:stations][1][:point].y - 4.0).abs < 1.0e-6,
              short.nil? ? 'nil' : short[:objects].to_s)
      end

      # Belokan chord terbesar pada polyline (radian). Dipakai untuk menurunkan
      # toleransi arah yang jujur: di ujung path arah = arah chord pertama/
      # terakhir, di titik sudut = miter.
      def max_chord_turn(polyline)
        directions = []
        index = 0
        while index < polyline.lengths.length
          directions << Vec.unit(Vec.delta(polyline.points[index], polyline.points[index + 1]))
          index += 1
        end
        worst = 0.0
        index = 1
        while index < directions.length
          a = directions[index - 1]
          b = directions[index]
          break if a.nil? || b.nil?
          dot = a.x * b.x + a.y * b.y + a.z * b.z
          dot = 1.0 if dot > 1.0
          angle = Math.acos(dot)
          worst = angle if angle > worst
          index += 1
        end
        worst
      end

      def arc_case(entities)
        center = pt(20, 0, 0)
        edge = nil
        begin
          arc = entities.add_arc(center, Geom::Vector3d.new(1, 0, 0), 10.0, 0.0,
                                 Math::PI / 2.0, 12)
          edge = arc.first_edge if arc.respond_to?(:first_edge)
        rescue StandardError
          edge = nil
        end
        segments = 12
        if edge.nil?
          previous = nil
          index = 0
          while index <= segments
            angle = (Math::PI / 2.0) * index / segments
            point = pt(20.0 + 10.0 * Math.cos(angle), 10.0 * Math.sin(angle), 0)
            if previous
              new_edge = entities.add_line(previous, point)
              edge = new_edge if edge.nil?
            end
            previous = point
            index += 1
          end
        end
        if edge.nil?
          check('path busur 90 derajat dibuat', false, 'gagal membuat arc')
          return
        end
        polyline = PathBuilder.polyline_from_edge(edge, Geom::Transformation.new)
        if polyline.nil?
          check('path busur terbaca', false, 'polyline nil')
          return
        end
        chord = 2.0 * 10.0 * Math.sin(Math::PI / 2.0 / segments / 2.0)
        expected_total = chord * segments
        check('panjang busur = jumlah chord', (polyline.total.to_f - expected_total).abs < 1.0e-4,
              PathArray.mm_text(polyline.total) + ' mm vs ' + PathArray.mm_text(expected_total) + ' mm')

        list = Layout.stations_even(polyline, 7)
        check('busur: 7 objek -> 7 stasiun', list.length == 7, list.length)

        # Busur itu bidang datar, jadi normal bidang HARUS terdeteksi
        # (planar = true). Ini pasangan dari kasus path lurus kolinear di
        # straight_case yang memang tidak punya bidang unik.
        arc_source = build_box(entities)
        arc_plan = Layout.plan(arc_source, polyline, 7,
                               { :axis => 'Z', :attach => 'origin', :flip => false })
        check('busur punya bidang unik (planar = true)',
              !arc_plan.nil? && arc_plan[:planar] == true,
              arc_plan.nil? ? 'plan nil' : arc_plan[:planar].inspect)

        turn = max_chord_turn(polyline)
        perp_limit = Math.sin(turn) + 1.0e-3
        smooth_limit = Math.cos(2.0 * turn) - 1.0e-3

        worst_radius = 0.0
        worst_perp = 0.0
        worst_flat = 0.0
        lowest_dot = 1.0
        previous_tangent = nil
        list.each do |station|
          point = station[:point]
          radius = Vec.distance(center, point)
          delta = (radius - 10.0).abs
          worst_radius = delta if delta > worst_radius
          radial = Vec.unit(Vec.delta(center, point))
          tangent = Vec.unit(station[:tangent])
          next if radial.nil? || tangent.nil?
          dot = radial.x * tangent.x + radial.y * tangent.y + radial.z * tangent.z
          worst_perp = dot.abs if dot.abs > worst_perp
          flat = tangent.z.abs
          worst_flat = flat if flat > worst_flat
          if previous_tangent
            smooth = previous_tangent.x * tangent.x + previous_tangent.y * tangent.y +
                     previous_tangent.z * tangent.z
            lowest_dot = smooth if smooth < lowest_dot
          end
          previous_tangent = tangent
        end
        check('semua stasiun duduk di busur R=10', worst_radius < 0.01,
              'deviasi ' + PathArray.mm_text(worst_radius) + ' mm')
        check('arah objek ikut tangent busur (batas sin(turn))', worst_perp <= perp_limit,
              'dot maks ' + worst_perp.round(6).to_s + ' <= ' + perp_limit.round(6).to_s +
              ', turn ' + (turn * 180.0 / Math::PI).round(3).to_s + ' deg')
        check('arah tetap di bidang path (tidak twist)', worst_flat < 1.0e-6,
              worst_flat.to_s)
        check('arah antar copy mulus (batas cos(2*turn))', lowest_dot >= smooth_limit,
              'dot min ' + lowest_dot.round(6).to_s + ' >= ' + smooth_limit.round(6).to_s)
      end

      def attach_case(entities)
        group = build_box(entities)
        origin_point = Layout.attach_point(group, 'origin')
        check('tempel origin = titik origin objek',
              (origin_point.x - group.transformation.origin.x).abs < 1.0e-9 &&
              (origin_point.y - group.transformation.origin.y).abs < 1.0e-9 &&
              (origin_point.z - group.transformation.origin.z).abs < 1.0e-9)
        bottom = Layout.attach_point(group, 'bbox_bottom')
        box = group.bounds
        check('tempel bbox_bottom di z minimum',
              (bottom.z - box.min.z).abs < 1.0e-9,
              'z ' + PathArray.mm_text(bottom.z) + ' mm, min ' + PathArray.mm_text(box.min.z) + ' mm')
        center = Layout.attach_point(group, 'bbox_center')
        check('tempel bbox_center di pusat kotak',
              (center.z - box.center.z).abs < 1.0e-9 &&
              (center.x - box.center.x).abs < 1.0e-9)
      end
    end
  end
end
