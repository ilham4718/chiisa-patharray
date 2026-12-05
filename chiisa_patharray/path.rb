# encoding: UTF-8
# Chiisa Path Array - membaca rantai edge menjadi polyline berurut:
# panjang tiap segmen, panjang total, titik & arah (tangent) pada jarak s.
#
# Kurva di SketchUp selalu tersusun dari edge lurus (chord), jadi rantai edge
# adalah jalur sebenarnya yang digambar user. Arah di titik sudut memakai
# turunan numerik (beda hingga), otomatis menghasilkan arah miter yang halus.

module Chiisa
  module PathArray
    class Polyline
      MAX_POINTS = 4000

      attr_reader :points, :lengths, :total, :normal

      def initialize(points, lengths, normal)
        @points  = points
        @lengths = lengths
        @normal  = normal
        sum = 0.0
        lengths.each { |value| sum = sum + value.to_f }
        @total = sum
      end

      def segment_count
        @lengths.length
      end

      # Titik pada jarak s dari awal path (s dalam inch, Float).
      def point_at(distance)
        return @points[0] if @points.length < 2 || @total <= 1.0e-9
        s = distance.to_f
        s = 0.0 if s < 0.0
        s = @total if s > @total
        walked = 0.0
        index = 0
        while index < @lengths.length
          length = @lengths[index].to_f
          last = (index == @lengths.length - 1)
          if last || s <= walked + length
            ratio = length <= 1.0e-12 ? 0.0 : (s - walked) / length
            a = @points[index]
            b = @points[index + 1]
            return Geom::Point3d.new(
              a.x.to_f + (b.x.to_f - a.x.to_f) * ratio,
              a.y.to_f + (b.y.to_f - a.y.to_f) * ratio,
              a.z.to_f + (b.z.to_f - a.z.to_f) * ratio
            )
          end
          walked = walked + length
          index += 1
        end
        @points[@points.length - 1]
      end

      # Arah path di jarak s. Memakai beda hingga kecil supaya titik sudut
      # menghasilkan arah miter (bukan lompatan 90 derajat).
      def tangent_at(distance)
        return Geom::Vector3d.new(0, 0, 0) if @points.length < 2 || @total <= 1.0e-9
        s = distance.to_f
        s = 0.0 if s < 0.0
        s = @total if s > @total
        span = @total * 0.002
        span = @total * 0.25 if span > @total * 0.25
        span = 1.0e-6 if span < 1.0e-6
        s0 = s - span
        s0 = 0.0 if s0 < 0.0
        s1 = s + span
        s1 = @total if s1 > @total
        a = point_at(s0)
        b = point_at(s1)
        direction = Vec.unit(Vec.delta(a, b))
        return direction unless direction.nil?
        segments_fallback
      end

      def segments_fallback
        return Geom::Vector3d.new(0, 0, 0) if @points.length < 2
        Vec.unit(Vec.delta(@points[0], @points[1])) ||
          Geom::Vector3d.new(0, 0, 0)
      end

      # Normal bidang kalau semua titik planar (toleransi 0.5 mm), selain itu nil.
      def self.detect_normal(points, tolerance = 0.02)
        return nil if points.nil? || points.length < 3
        origin = points[0]
        normal = nil
        index = 1
        while index < points.length - 1
          a = Vec.delta(origin, points[index])
          b = Vec.delta(origin, points[index + 1])
          candidate = a.nil? || b.nil? ? nil : Vec.cross(a, b)
          candidate = nil if candidate.nil? || Vec.unit(candidate).nil?
          if candidate
            normal = Vec.unit(candidate)
            break
          end
          index += 1
        end
        return nil if normal.nil?
        points.each do |point|
          v = Vec.delta(origin, point)
          next if v.nil?
          height = v.x * normal.x + v.y * normal.y + v.z * normal.z
          return nil if height.abs > tolerance
        end
        normal
      end
    end

    module PathBuilder
      module_function

      MAX_EDGES = 4000

      def transformed_point(point, tr)
        return point if tr.nil?
        tr * Geom::Point3d.new(point.x.to_f, point.y.to_f, point.z.to_f)
      end

      def degenerate?(edge)
        a = edge.start.position
        b = edge.end.position
        Vec.distance(a, b) < 1.0e-9
      rescue StandardError
        true
      end

      # Edge berikutnya dari vertex, diutamakan yang paling segaris dengan arah
      # datang (incoming). Vertex bercabang -> ambil yang paling lurus, dan
      # kalau tidak ada yang lurus (>0.5) berhenti supaya tidak nyasar ke
      # geometri lain.
      def next_edge(vertex, used, incoming)
        return nil if vertex.nil?
        candidates = []
        begin
          vertex.edges.each do |edge|
            next if edge.nil?
            next if used[edge.entityID]
            next if degenerate?(edge)
            candidates << edge
          end
        rescue StandardError
          return nil
        end
        return nil if candidates.empty?
        return candidates[0] if candidates.length == 1
        best = nil
        best_dot = -2.0
        vertex_point = vertex.position
        candidates.each do |edge|
          far = edge.start.entityID == vertex.entityID ? edge.end : edge.start
          direction = Vec.unit(Vec.delta(vertex_point, far.position))
          next if direction.nil?
          dot = direction.x * incoming.x + direction.y * incoming.y +
                direction.z * incoming.z
          if dot > best_dot
            best_dot = dot
            best = edge
          end
        end
        return nil if best.nil?
        return nil if best_dot < 0.5
        best
      end

      # Rantai edge berurut, dimulai dari start_edge dan melebar dua arah.
      # Hasil: array segmen [:a => Point3d, :b => Point3d] di ruang konteks.
      def ordered_segments(start_edge, tr)
        used = {}
        used[start_edge.entityID] = true
        a0 = transformed_point(start_edge.start.position, tr)
        b0 = transformed_point(start_edge.end.position, tr)
        head = [[a0, b0]]

        # maju dari ujung end
        previous = a0
        vertex = start_edge.end
        incoming = Vec.unit(Vec.delta(previous, transformed_point(vertex.position, tr)))
        guard = 0
        while incoming && guard < MAX_EDGES
          guard += 1
          edge = next_edge(vertex, used, incoming)
          break if edge.nil?
          used[edge.entityID] = true
          from = transformed_point(edge.start.position, tr)
          to = transformed_point(edge.end.position, tr)
          if edge.start.entityID == vertex.entityID
            segment = [from, to]
            next_vertex = edge.end
          else
            segment = [to, from]
            next_vertex = edge.start
          end
          head << segment
          previous = transformed_point(vertex.position, tr)
          vertex = next_vertex
          incoming = Vec.unit(Vec.delta(previous, transformed_point(vertex.position, tr)))
        end

        # mundur dari ujung start
        tail = []
        previous = b0
        vertex = start_edge.start
        incoming = Vec.unit(Vec.delta(previous, transformed_point(vertex.position, tr)))
        guard = 0
        while incoming && guard < MAX_EDGES
          guard += 1
          edge = next_edge(vertex, used, incoming)
          break if edge.nil?
          used[edge.entityID] = true
          from = transformed_point(edge.start.position, tr)
          to = transformed_point(edge.end.position, tr)
          if edge.end.entityID == vertex.entityID
            segment = [from, to]
            next_vertex = edge.start
          else
            segment = [to, from]
            next_vertex = edge.end
          end
          tail.unshift(segment)
          previous = transformed_point(vertex.position, tr)
          vertex = next_vertex
          incoming = Vec.unit(Vec.delta(previous, transformed_point(vertex.position, tr)))
        end

        tail + head
      end

      # Polyline dari satu edge (rantai tersambung ikut terbaca).
      # tr = transformasi edge -> ruang konteks yang sedang digambar.
      def polyline_from_edge(edge, tr = nil)
        return nil if edge.nil?
        segments = ordered_segments(edge, tr)
        return nil if segments.empty?
        points = [segments[0][0]]
        lengths = []
        segments.each do |segment|
          length = Vec.distance(segment[0], segment[1])
          next if length < 1.0e-9 && points.length > 1
          lengths << length
          points << segment[1]
        end
        return nil if lengths.empty?
        return nil if points.length > Polyline::MAX_POINTS
        Polyline.new(points, lengths, Polyline.detect_normal(points))
      rescue StandardError
        nil
      end
    end
  end
end
