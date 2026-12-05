# encoding: UTF-8
# Chiisa Path Array - matematika: vektor, rotasi, stasiun, titik tempel.
#
# PENTING (pelajaran dari Chiisa Concentric v1.2.6):
# Vector3d#length, Point3d#distance, dan radius mengembalikan objek Length,
# bukan Float. Perbandingan Length < Float bisa selalu false tanpa error.
# Di file ini semua panjang dihitung sendiri (Math.sqrt) sehingga Float,
# atau dipaksa .to_f sebelum dibandingkan.

module Chiisa
  module PathArray
    AXIS_KEYS   = ['X', 'Y', 'Z']
    ATTACH_KEYS = ['origin', 'bbox_bottom', 'bbox_center']
    # 'divide'  : jarak = panjang path / N  (N pembagi, N+1 objek)
    # 'spacing' : jarak ditentukan user, jumlah objek dihitung otomatis
    MODE_KEYS   = ['divide', 'spacing']

    def self.instance?(entity)
      return false if entity.nil?
      entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
    end

    # Panjang dalam inch (satuan internal SketchUp) -> teks mm.
    def self.mm_text(inches)
      (inches.to_f * 25.4).round(2).to_s
    end

    def self.mm(inches)
      inches.to_f * 25.4
    end

    module Vec
      module_function

      ORIGIN = Geom::Point3d.new(0, 0, 0)

      def finite_number?(value)
        return false if value.nil?
        return false unless value.respond_to?(:to_f)
        begin
          value.to_f.finite?
        rescue StandardError
          false
        end
      end

      def finite_point?(point)
        return false if point.nil?
        return false unless point.respond_to?(:x) && point.respond_to?(:y) &&
                            point.respond_to?(:z)
        finite_number?(point.x) && finite_number?(point.y) && finite_number?(point.z)
      end

      # Vektor satuan hasil hitung sendiri (bukan Vector3d#normalize).
      def unit(vector)
        return nil if vector.nil?
        unless vector.respond_to?(:x) && vector.respond_to?(:y) &&
               vector.respond_to?(:z)
          return nil
        end
        x = vector.x.to_f
        y = vector.y.to_f
        z = vector.z.to_f
        return nil unless finite_number?(x) && finite_number?(y) && finite_number?(z)
        len = Math.sqrt(x * x + y * y + z * z)
        return nil if len < 1.0e-9
        Geom::Vector3d.new(x / len, y / len, z / len)
      end

      def cross(a, b)
        return nil if a.nil? || b.nil?
        Geom::Vector3d.new(
          a.y.to_f * b.z.to_f - a.z.to_f * b.y.to_f,
          a.z.to_f * b.x.to_f - a.x.to_f * b.z.to_f,
          a.x.to_f * b.y.to_f - a.y.to_f * b.x.to_f
        )
      end

      # Vektor p1 -> p2 sebagai Vector3d (Float murni).
      def delta(from_point, to_point)
        return nil if from_point.nil? || to_point.nil?
        Geom::Vector3d.new(
          to_point.x.to_f - from_point.x.to_f,
          to_point.y.to_f - from_point.y.to_f,
          to_point.z.to_f - from_point.z.to_f
        )
      end

      def distance(from_point, to_point)
        v = delta(from_point, to_point)
        return 0.0 if v.nil?
        Math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
      end

      def scale(vector, factor)
        Geom::Vector3d.new(vector.x.to_f * factor, vector.y.to_f * factor,
                           vector.z.to_f * factor)
      end

      # Vektor tegak lurus sembarang terhadap v (dipakai untuk kasus 180 derajat).
      def perpendicular(vector)
        u = unit(vector)
        return nil if u.nil?
        ref = u.x.abs < 0.9 ? Geom::Vector3d.new(1, 0, 0) : Geom::Vector3d.new(0, 1, 0)
        unit(cross(u, ref))
      end

      # Rotasi bawaan SketchUp, dengan validasi supaya tidak memicu
      # "Cannot create unit vector from zero length vector".
      def rotation(point, axis, angle)
        k = unit(axis)
        return nil if k.nil?
        return nil unless finite_number?(angle)
        return nil if angle.abs < 1.0e-12
        pivot = point
        pivot = ORIGIN if finite_point?(pivot) == false
        begin
          Geom::Transformation.rotation(pivot, k, angle)
        rescue StandardError
          nil
        end
      end

      # Rotasi minimal yang memetakan arah 'from' ke arah 'to' (pivot di origin).
      def minimal_rotation(from, to)
        a = unit(from)
        b = unit(to)
        return nil if a.nil? || b.nil?
        dot = a.x * b.x + a.y * b.y + a.z * b.z
        dot = 1.0 if dot > 1.0
        dot = -1.0 if dot < -1.0
        return Geom::Transformation.new if dot > 1.0 - 1.0e-9
        if dot < -1.0 + 1.0e-9
          axis = perpendicular(a)
          return nil if axis.nil?
          return rotation(ORIGIN, axis, Math::PI)
        end
        axis = unit(cross(a, b))
        return nil if axis.nil?
        rotation(ORIGIN, axis, Math.acos(dot))
      end

      # Rotasi planar: dari t0 ke t1 dengan sumbu normal bidang.
      # Lebih stabil daripada minimal_rotation karena tidak menimbulkan twist.
      def planar_rotation(t0, t1, normal)
        a = unit(t0)
        b = unit(t1)
        n = unit(normal)
        return nil if a.nil? || b.nil? || n.nil?
        c = cross(a, b)
        return nil if c.nil?
        sin_part = c.x * n.x + c.y * n.y + c.z * n.z
        cos_part = a.x * b.x + a.y * b.y + a.z * b.z
        return nil unless finite_number?(sin_part) && finite_number?(cos_part)
        return Geom::Transformation.new if sin_part.abs < 1.0e-9 &&
                                           cos_part > 0.0
        rotation(ORIGIN, n, Math.atan2(sin_part, cos_part))
      end

      # Transformasi vektor lewat titik (tidak bergantung pada perilaku
      # Transformation * Vector3d yang bisa beda antar versi SketchUp).
      def vector_through(tr, vector)
        return nil if tr.nil? || vector.nil?
        unless vector.respond_to?(:x) && vector.respond_to?(:y) &&
               vector.respond_to?(:z)
          return nil
        end
        a = tr * Geom::Point3d.new(0, 0, 0)
        b = tr * Geom::Point3d.new(vector.x.to_f, vector.y.to_f, vector.z.to_f)
        delta(a, b)
      end

      def translation(point)
        return Geom::Transformation.new if point.nil?
        Geom::Transformation.translation(
          Geom::Point3d.new(point.x.to_f, point.y.to_f, point.z.to_f)
        )
      end

      def negation(point)
        return nil if point.nil?
        Geom::Point3d.new(-point.x.to_f, -point.y.to_f, -point.z.to_f)
      end
    end

    module Layout
      module_function

      AXES = {
        'X' => [1.0, 0.0, 0.0],
        'Y' => [0.0, 1.0, 0.0],
        'Z' => [0.0, 0.0, 1.0]
      }.freeze

      def axis_key(key)
        text = key.to_s.upcase
        AXIS_KEYS.include?(text) ? text : 'Z'
      end

      def attach_key(key)
        text = key.to_s.downcase
        ATTACH_KEYS.include?(text) ? text : 'origin'
      end

      # 'divide' (bagi rata) atau 'spacing' (jarak tetap).
      def mode_key(key)
        text = key.to_s.downcase
        MODE_KEYS.include?(text) ? text : 'divide'
      end

      # mm (angka yang diketik user) -> inch (satuan internal SketchUp).
      def mm_to_inch(value)
        value.to_f / 25.4
      end

      def axis_vector(key)
        values = AXES[axis_key(key)]
        Geom::Vector3d.new(values[0], values[1], values[2])
      end

      # Jumlah objek minimal 1. 0 / kosong dipakai sebagai "otomatis" pada
      # mode jarak tetap, jadi pemanggil yang memutuskan artinya.
      def safe_objects(value)
        n = value.to_i
        n < 0 ? 0 : n
      end

      # Mode bagi rata dengan n objek: jarak = L / (n - 1).
      # n = 1 -> hanya satu objek di titik awal (tidak ada jarak).
      def spacing_even(polyline, objects)
        n = safe_objects(objects)
        return 0.0 if n <= 1
        polyline.total.to_f / (n - 1).to_f
      end

      # Stasiun mode bagi rata: n objek, ujung awal & akhir terisi.
      def stations_even(polyline, objects)
        n = safe_objects(objects)
        n = 1 if n < 1
        total = polyline.total.to_f
        if n == 1 || total <= 1.0e-9
          return [{
            :index   => 0,
            :s       => 0.0,
            :point   => polyline.point_at(0.0),
            :tangent => polyline.tangent_at(0.0)
          }]
        end
        step = total / (n - 1).to_f
        list = []
        i = 0
        while i < n
          s = step * i
          s = total if s > total
          list << {
            :index   => i,
            :s       => s,
            :point   => polyline.point_at(s),
            :tangent => polyline.tangent_at(s)
          }
          i += 1
        end
        list
      end

      # Jumlah objek maksimum untuk jarak tetap: k = floor(L / d), objek = k + 1.
      # Epsilon 1e-9 mencegah L/d = 2.9999999 dibulatkan turun jadi 2
      # (kehilangan satu objek di ujung).
      def count_by_spacing(polyline, spacing_inches)
        return 1 if polyline.nil?
        total = polyline.total.to_f
        step = spacing_inches.to_f
        return 1 if step <= 1.0e-9
        return 1 if total <= 1.0e-9
        k = ((total / step) + 1.0e-9).floor
        k = 0 if k < 0
        k + 1
      end

      # Stasiun jarak tetap: s_i = i * d.
      # max_objects = 0/nil -> semua yang muat; kalau diisi, dipakai yang
      # lebih kecil antara permintaan dan batas path (tidak pernah melebihi).
      def stations_by_spacing(polyline, spacing_inches, max_objects = 0)
        step = spacing_inches.to_f
        return [] if step <= 1.0e-9
        total = polyline.total.to_f
        batas = count_by_spacing(polyline, step)
        minta = max_objects.to_i
        count = (minta >= 1 && minta < batas) ? minta : batas
        return [] if count < 1
        list = []
        i = 0
        while i < count
          s = step * i
          s = total if s > total
          list << {
            :index   => i,
            :s       => s,
            :point   => polyline.point_at(s),
            :tangent => polyline.tangent_at(s)
          }
          i += 1
        end
        list
      end

      # Sisa panjang path yang tidak terpakai pada mode jarak tetap.
      def leftover_by_spacing(polyline, spacing_inches, max_objects = 0)
        return 0.0 if polyline.nil?
        list = stations_by_spacing(polyline, spacing_inches, max_objects)
        return polyline.total.to_f if list.empty?
        total = polyline.total.to_f
        sisa = total - list[list.length - 1][:s].to_f
        sisa < 1.0e-9 ? 0.0 : sisa
      end

      # Titik tempel objek di ruang konteksnya.
      # origin      : titik origin group/component
      # bbox_bottom : tengah alas bounding box (Z minimum)
      # bbox_center : pusat bounding box
      def attach_point(instance, mode)
        key = attach_key(mode)
        return instance.transformation.origin if key == 'origin'
        box = nil
        begin
          box = instance.bounds
        rescue StandardError
          box = nil
        end
        if box.nil?
          return instance.transformation.origin
        end
        center = box.center
        if key == 'bbox_bottom'
          return Geom::Point3d.new(center.x, center.y, box.min.z)
        end
        Geom::Point3d.new(center.x, center.y, center.z)
      end

      # Rencana array. Mengembalikan Hash:
      #   :stations (array entri :delta = transform ruang konteks)
      #   :spacing, :total, :skipped, :planar, :mode, :leftover,
      #   :objects, :max_objects, :capped, :requested
      #
      # count (arg ke-3) = jumlah objek yang diminta (mode bagi rata).
      # options[:mode]    : 'divide' (default) atau 'spacing'
      # options[:spacing] : jarak dalam inch, dipakai kalau mode == 'spacing'
      # options[:objects] : jumlah objek yang diminta pada mode spacing
      #                     (0 / nil = semua yang muat)
      def plan(source, polyline, count, options)
        opts = options || {}
        mode = mode_key(opts[:mode])
        list = nil
        max_objects = 0
        capped = false
        requested = count.to_i
        if mode == 'spacing'
          step = opts[:spacing].to_f
          max_objects = count_by_spacing(polyline, step)
          minta = opts[:objects].to_i
          jumlah = (minta >= 1 && minta < max_objects) ? minta : max_objects
          list = stations_by_spacing(polyline, step, jumlah)
          capped = (minta >= 1 && minta > max_objects)
          requested = minta
        else
          list = stations_even(polyline, requested)
        end
        return nil if list.empty?
        base_tr = source.transformation
        base_tangent = Vec.unit(list[0][:tangent])
        return nil if base_tangent.nil?
        attach = attach_point(source, opts[:attach])
        return nil unless Vec.finite_point?(attach)
        base_dir = Vec.unit(Vec.vector_through(base_tr, axis_vector(opts[:axis])))
        return nil if base_dir.nil?

        align_to_path = Vec.minimal_rotation(base_dir, base_tangent)
        return nil if align_to_path.nil?

        normal = polyline.normal
        inverse = Vec.translation(Vec.negation(attach))
        entries = []
        skipped = 0
        list.each do |station|
          tangent = Vec.unit(station[:tangent])
          if tangent.nil?
            skipped += 1
            next
          end
          along = nil
          along = Vec.planar_rotation(base_tangent, tangent, normal) if normal
          along = Vec.minimal_rotation(base_tangent, tangent) if along.nil?
          if along.nil?
            skipped += 1
            next
          end
          rotation = along * align_to_path
          if opts[:flip]
            axis = Vec.cross(tangent, normal)
            if Vec.unit(axis).nil?
              axis = Vec.cross(tangent, Geom::Vector3d.new(0, 0, 1))
            end
            if Vec.unit(axis).nil?
              axis = Vec.perpendicular(tangent)
            end
            flipped = Vec.rotation(Vec::ORIGIN, axis, Math::PI)
            rotation = flipped * rotation unless flipped.nil?
          end
          delta = Vec.translation(station[:point]) * rotation * inverse
          entries << {
            :index   => station[:index],
            :s       => station[:s],
            :point   => station[:point],
            :tangent => tangent,
            :delta   => delta
          }
        end
        return nil if entries.empty?
        if mode == 'spacing'
          actual_spacing = opts[:spacing].to_f
          sisa = leftover_by_spacing(polyline, opts[:spacing], entries.length)
        else
          actual_spacing = spacing_even(polyline, requested)
          sisa = 0.0
        end
        {
          :stations => entries,
          :spacing  => actual_spacing,
          :total    => polyline.total.to_f,
          :skipped  => skipped,
          :planar   => !normal.nil?,
          :mode     => mode,
          :leftover => sisa,
          :objects  => entries.length,
          :max_objects => max_objects,
          :capped   => capped,
          :requested => requested
        }
      end
    end

    module Apply
      module_function

      def definition_of(entity)
        if entity.is_a?(Sketchup::ComponentInstance)
          return entity.definition
        end
        if entity.is_a?(Sketchup::Group)
          return entity.entities.parent
        end
        nil
      rescue StandardError
        nil
      end

      # copy di parent yang sama dengan sumber (tool memastikan sumber ada
      # langsung di active_entities supaya koordinat path & objek satu ruang).
      # Group punya Group#copy; ComponentInstance memakai Entities#add_instance.
      def copy_instance(source, new_transform)
        if source.is_a?(Sketchup::Group)
          group_copy = nil
          begin
            group_copy = source.copy
          rescue StandardError
            group_copy = nil
          end
          if group_copy
            begin
              group_copy.transformation = new_transform
              return group_copy
            rescue StandardError
              return nil
            end
          end
        end
        definition = definition_of(source)
        parent = source.parent
        return nil if definition.nil? || parent.nil?
        begin
          parent.add_instance(definition, new_transform)
        rescue StandardError
          nil
        end
      end

      # Jalankan array. Objek sumber dipakai sebagai elemen ke-0 (tidak
      # diduplikasi), sisanya copy baru. Semua dalam satu operasi undo.
      def run(source, polyline, count, options)
        return nil if source.nil? || polyline.nil?
        plan = Layout.plan(source, polyline, count, options)
        return nil if plan.nil?
        entries = plan[:stations]
        return nil if entries.empty?
        model = source.model
        base_tr = source.transformation
        created = []
        model.start_operation('Chiisa: Path Array', true)
        begin
          source.transformation = entries[0][:delta] * base_tr
          index = 1
          while index < entries.length
            target = entries[index][:delta] * base_tr
            copy = copy_instance(source, target)
            if copy.nil?
              raise 'Gagal menduplikasi objek ke stasiun ' + index.to_s
            end
            created << copy
            index += 1
          end
          model.commit_operation
        rescue StandardError => error
          begin
            model.abort_operation
          rescue StandardError
            nil
          end
          raise error
        end
        { :plan => plan, :created => created }
      end
    end
  end
end
