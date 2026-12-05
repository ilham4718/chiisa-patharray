# encoding: UTF-8
# Uji logika Chiisa Path Array di Ruby asli (tanpa SketchUp).
# Menjalankan file yang SAMA dengan yang dipakai plugin: layout.rb & path.rb.

require File.join(__dir__, 'sketchup_stub')
$LOAD_PATH.unshift(File.join(__dir__, 'stub_lib'))

ROOT = 'D:/AI PROJECT/sketchup/chiisa_patharray_src/chiisa_patharray'
require File.join(ROOT, 'layout.rb')
require File.join(ROOT, 'path.rb')

PT = lambda { |x, y, z| Geom::Point3d.new(x.to_f, y.to_f, z.to_f) }
V3 = lambda { |x, y, z| Geom::Vector3d.new(x.to_f, y.to_f, z.to_f) }

$pass = 0
$fail = 0

def check(name, condition, data = nil)
  if condition
    $pass += 1
    puts format('PASS  %-52s %s', name, data.to_s)
  else
    $fail += 1
    puts format('FAIL  %-52s %s', name, data.to_s)
  end
end

def mm(inches)
  Chiisa::PathArray.mm_text(inches)
end

# ---------- fake entity graph ----------

class FakeVertex
  attr_reader :position, :entityID
  attr_accessor :edges
  def initialize(point, id)
    @position = point
    @entityID = id
    @edges = []
  end
end

class FakeEdge
  attr_reader :start, :end, :entityID, :curve
  def initialize(a, b, id, curve = nil)
    @start = a
    @end = b
    @entityID = id
    @curve = curve
    a.edges << self
    b.edges << self
  end
end

class FakeBounds
  attr_reader :min, :max
  def initialize(min_point, max_point)
    @min = min_point
    @max = max_point
  end
  def center
    Geom::Point3d.new((@min.x + @max.x) / 2.0,
                      (@min.y + @max.y) / 2.0,
                      (@min.z + @max.z) / 2.0)
  end
end

class FakeModel
  attr_reader :ops
  def initialize
    @ops = []
  end
  def start_operation(name, _flag = false)
    @ops << [:start, name]
    true
  end
  def commit_operation
    @ops << [:commit]
    true
  end
  def abort_operation
    @ops << [:abort]
    true
  end
end

class FakeInstance < Sketchup::Group
  attr_accessor :transformation
  attr_reader :bounds, :parent, :model, :created
  def initialize(tr, bounds, parent, model)
    @transformation = tr
    @bounds = bounds
    @parent = parent
    @model = model
    @created = []
  end
  def copy
    clone = FakeInstance.new(@transformation, @bounds, @parent, @model)
    @created << clone
    clone
  end
end

class FakeDefinition
  attr_reader :name
  def initialize(name)
    @name = name
  end
end

class FakeContainer
  attr_reader :added, :model
  def initialize(model)
    @added = []
    @model = model
  end
  def add_instance(definition, transform)
    instance = FakeComponent.new(transform, definition, self, @model)
    @added << instance
    instance
  end
end

class FakeComponent < Sketchup::ComponentInstance
  attr_accessor :transformation
  attr_reader :definition, :parent, :model, :created
  def initialize(tr, definition, parent, model)
    @transformation = tr
    @definition = definition
    @parent = parent
    @model = model
    @created = []
  end
  def bounds
    FakeBounds.new(PT.call(0, 0, 0), PT.call(2, 2, 2))
  end
end

ID = [0]

def vertex(x, y, z)
  ID[0] += 1
  FakeVertex.new(PT.call(x, y, z), ID[0])
end

def edge(a, b)
  ID[0] += 1
  FakeEdge.new(a, b, ID[0])
end

# ---------- 1. rantai lurus ----------

puts '--- rantai edge ---'
v0 = vertex(5, 0, 0)
v1 = vertex(5, 5, 0)
v2 = vertex(5, 10, 0)
e1 = edge(v0, v1)
edge(v1, v2)
straight = Chiisa::PathArray::PathBuilder.polyline_from_edge(e1, nil)
check('path 2 edge terbaca', !straight.nil? && (straight.total.to_f - 10.0).abs < 1.0e-9,
      'total ' + mm(straight.total) + ' mm, titik ' + straight.points.length.to_s)
check('arah awal lurus = +Y', straight.tangent_at(0.0).y > 0.9999)
check('arah akhir lurus = +Y', straight.tangent_at(straight.total).y > 0.9999)

# rantai diambil dari edge kedua juga harus sama panjang
second = Chiisa::PathArray::PathBuilder.polyline_from_edge(v1.edges[1], nil)
check('baca dari edge kedua tetap 10 in', (second.total.to_f - 10.0).abs < 1.0e-9,
      mm(second.total) + ' mm')

# ---------- 2. cabang di tengah ----------

v3 = vertex(5, 5, 0)
branch = edge(v1, v3) # edge ganda (panjang nol) di vertex yang sama -> diabaikan
side = vertex(15, 5, 0)
edge(v1, side) # cabang 90 derajat di tengah path
straight_branch = Chiisa::PathArray::PathBuilder.polyline_from_edge(e1, nil)
check('cabang 90 derajat tidak ikut terbaca',
      (straight_branch.total.to_f - 10.0).abs < 1.0e-9,
      'total ' + mm(straight_branch.total) + ' mm')
check('edge nol diabaikan', !branch.nil?)

# ---------- 3. busur 90 derajat (12 chord) ----------

puts '--- busur ---'
center = PT.call(20, 0, 0)
radius = 10.0
segments = 12
points = []
index = 0
while index <= segments
  angle = (Math::PI / 2.0) * index.to_f / segments.to_f
  points << PT.call(center.x + radius * Math.cos(angle),
                    center.y + radius * Math.sin(angle), 0)
  index += 1
end
vertices = []
points.each { |point| vertices << FakeVertex.new(point, (ID[0] += 1)) }
arc_first = nil
index = 0
while index < vertices.length - 1
  new_edge = FakeEdge.new(vertices[index], vertices[index + 1], (ID[0] += 1))
  arc_first = new_edge if arc_first.nil?
  index += 1
end
arc = Chiisa::PathArray::PathBuilder.polyline_from_edge(arc_first, nil)
chord = 2.0 * radius * Math.sin(Math::PI / 2.0 / segments / 2.0)
check('busur terbaca utuh 12 chord', !arc.nil? && arc.points.length == 13,
      'titik ' + (arc.nil? ? 0 : arc.points.length).to_s)
check('panjang busur = 12 x chord', (arc.total - chord * segments).abs < 1.0e-9,
      mm(arc.total) + ' mm vs ' + mm(chord * segments) + ' mm')
check('busur dianggap planar', !arc.normal.nil?,
      arc.normal.nil? ? 'nil' : arc.normal.to_a.inspect)

# ---------- 4. plan: lurus, sumbu Z -> +Y ----------

puts '--- plan array ---'
model = FakeModel.new
box_bounds = FakeBounds.new(PT.call(0, 0, 0), PT.call(1, 1, 1))
source = FakeInstance.new(Geom::Transformation.new, box_bounds, :parent_entities, model)
opts = { :axis => 'Z', :attach => 'origin', :flip => false }
plan = Chiisa::PathArray::Layout.plan(source, straight, 5, opts)
check('5 objek -> 5 stasiun', plan[:stations].length == 5, plan[:stations].length)
check('jarak = L/(n-1) = 2.5 in', (plan[:spacing] - 2.5).abs < 1.0e-9, mm(plan[:spacing]) + ' mm')

first = plan[:stations][0]
origin_at_path = first[:delta] * PT.call(0, 0, 0)
check('origin objek tepat di titik path',
      origin_at_path.distance(first[:point]) < 1.0e-9, first[:point].inspect)

forward = Chiisa::PathArray::Vec.unit(first[:delta] * V3.call(0, 0, 1))
check('sumbu Z objek -> arah path', !forward.nil? && forward.y > 0.9999,
      forward.nil? ? 'nil' : forward.to_a.inspect)

no_scale = (first[:delta] * PT.call(1, 0, 0)).distance(first[:delta] * PT.call(0, 0, 0))
check('tidak ada scaling', (no_scale - 1.0).abs < 1.0e-9, no_scale)

worst = 0.0
index = 0
while index < plan[:stations].length
  station = plan[:stations][index]
  moved = station[:delta] * PT.call(0, 0, 0)
  delta = moved.distance(station[:point])
  worst = delta if delta > worst
  index += 1
end
check('semua stasiun menempel di path', worst < 1.0e-9, mm(worst) + ' mm')

# flip
flip_plan = Chiisa::PathArray::Layout.plan(source, straight, 5,
                                           { :axis => 'Z', :attach => 'origin', :flip => true })
flip_forward = Chiisa::PathArray::Vec.unit(flip_plan[:stations][0][:delta] * V3.call(0, 0, 1))
check('tombol R membalik arah', !flip_forward.nil? && flip_forward.y < -0.9999,
      flip_forward.nil? ? 'nil' : flip_forward.to_a.inspect)

# attach titik lain
plan_bottom = Chiisa::PathArray::Layout.plan(source, straight, 5,
                                             { :axis => 'Z', :attach => 'bbox_bottom', :flip => false })
attach_point = Chiisa::PathArray::Layout.attach_point(source, 'bbox_bottom')
check('titik tempel bbox_bottom di alas',
      (attach_point.z).abs < 1.0e-9 && (attach_point.x - 0.5).abs < 1.0e-9,
      attach_point.inspect)
moved_bottom = plan_bottom[:stations][1][:delta] * attach_point
check('alas objek dudah di titik path', moved_bottom.distance(plan_bottom[:stations][1][:point]) < 1.0e-9)

# ---------- 5. plan di busur ----------

arc_plan = Chiisa::PathArray::Layout.plan(source, arc, 7, opts)
check('busur 7 objek -> 7 stasiun', arc_plan[:stations].length == 7, arc_plan[:stations].length)

# Batas geometris: chord busur punya belokan `turn` per segmen. Arah di ujung
# path = arah chord pertama/terakhir (memang begitu geometrinya), di titik
# sudut = miter. Jadi deviasi terhadap jari-jari <= sin(turn) dan selisih
# antar stasiun (2 chord) <= 2*turn.
turn_dirs = []
index = 0
while index < arc.lengths.length
  turn_dirs << Chiisa::PathArray::Vec.unit(
    Chiisa::PathArray::Vec.delta(arc.points[index], arc.points[index + 1])
  )
  index += 1
end
max_turn = 0.0
index = 1
while index < turn_dirs.length
  dot = turn_dirs[index - 1].x * turn_dirs[index].x +
        turn_dirs[index - 1].y * turn_dirs[index].y +
        turn_dirs[index - 1].z * turn_dirs[index].z
  angle = Math.acos(dot > 1.0 ? 1.0 : dot)
  max_turn = angle if angle > max_turn
  index += 1
end
perp_limit = Math.sin(max_turn) + 1.0e-3
smooth_limit = Math.cos(2.0 * max_turn) - 1.0e-3

worst_radius = 0.0
worst_perp = 0.0
worst_out_of_plane = 0.0
lowest_dot = 1.0
previous = nil
arc_plan[:stations].each do |station|
  moved = station[:delta] * PT.call(0, 0, 0)
  radial = Chiisa::PathArray::Vec.unit(Chiisa::PathArray::Vec.delta(center, moved))
  forward_arc = Chiisa::PathArray::Vec.unit(station[:delta] * V3.call(0, 0, 1))
  deviation = (moved.distance(center) - radius).abs
  worst_radius = deviation if deviation > worst_radius
  dot = radial.x * forward_arc.x + radial.y * forward_arc.y + radial.z * forward_arc.z
  worst_perp = dot.abs if dot.abs > worst_perp
  worst_out_of_plane = forward_arc.z.abs if forward_arc.z.abs > worst_out_of_plane
  if previous
    smooth = previous.x * forward_arc.x + previous.y * forward_arc.y + previous.z * forward_arc.z
    lowest_dot = smooth if smooth < lowest_dot
  end
  previous = forward_arc
end
check('semua objek duduk di busur R=10', worst_radius < 0.01, mm(worst_radius) + ' mm')
check('sumbu objek tegak lurus jari-jari (batas sin(turn))', worst_perp <= perp_limit,
      'dot maks ' + worst_perp.round(6).to_s + ' <= ' + perp_limit.round(6).to_s +
      ', turn ' + (max_turn * 180.0 / Math::PI).round(3).to_s + ' deg')
check('tidak ada twist keluar bidang', worst_out_of_plane < 1.0e-9,
      worst_out_of_plane.to_s)
check('arah antar objek mulus (batas cos(2*turn))', lowest_dot >= smooth_limit,
      'dot min ' + lowest_dot.round(6).to_s + ' >= ' + smooth_limit.round(6).to_s)
check('busur tidak twist (planar rotation aktif)', arc_plan[:planar] == true)

# busur: jarak antar objek terukur di sepanjang path (bukan garis lurus)
check('jarak = panjang busur / N', (arc_plan[:spacing] - arc.total / 6.0).abs < 1.0e-9,
      mm(arc_plan[:spacing]) + ' mm')

# ---------- 6. Apply.run ----------

puts '--- apply ---'
apply_model = FakeModel.new
apply_source = FakeInstance.new(Geom::Transformation.new, box_bounds, :parent_entities, apply_model)
result = Chiisa::PathArray::Apply.run(apply_source, straight, 5, opts)
check('Apply membuat 4 copy (5 objek)', !result.nil? && result[:created].length == 4,
      result.nil? ? 'nil' : result[:created].length)
check('operasi undo tunggal (start lalu commit)', apply_model.ops == [[:start, 'Chiisa: Path Array'], [:commit]],
      apply_model.ops.inspect)

instances = [apply_source] + result[:created]
expected = [[5, 0], [5, 2.5], [5, 5], [5, 7.5], [5, 10]]
worst = 0.0
index = 0
while index < expected.length
  origin = instances[index].transformation.origin
  dx = (origin.x - expected[index][0]).abs
  dy = (origin.y - expected[index][1]).abs
  dz = origin.z.abs
  worst = dx if dx > worst
  worst = dy if dy > worst
  worst = dz if dz > worst
  index += 1
end
check('objek sumber jadi elemen ke-0, sisa copy', worst < 1.0e-9,
      'selisih ' + mm(worst) + ' mm')

# ---------- 6b. Apply.run dengan component ----------

puts '--- apply component ---'
comp_model = FakeModel.new
container = FakeContainer.new(comp_model)
definition = FakeDefinition.new('Bracket')
component = FakeComponent.new(Geom::Transformation.new, definition, container, comp_model)
comp_result = Chiisa::PathArray::Apply.run(component, straight, 5, opts)
check('component: 4 copy lewat add_instance',
      !comp_result.nil? && comp_result[:created].length == 4,
      comp_result.nil? ? 'nil' : comp_result[:created].length)
if comp_result
  shared = true
  comp_result[:created].each { |copy| shared = false unless copy.definition.equal?(definition) }
  check('component: definisi sama (hemat memori)', shared)
  origin_ok = (comp_result[:created][0].transformation.origin.y - 2.5).abs < 1.0e-9
  check('component: copy pertama di s = L/N', origin_ok,
        comp_result[:created][0].transformation.origin.inspect)
end

# ---------- 7. kasus ekstrem ----------

puts '--- kasus ekstrem ---'
zero_plan = Chiisa::PathArray::Layout.plan(source, straight, 0, opts)
check('jumlah objek 0 dipaksa jadi 1', zero_plan[:stations].length == 1,
      zero_plan[:stations].length)
negative_plan = Chiisa::PathArray::Layout.plan(source, straight, -7, opts)
check('jumlah objek negatif dipaksa jadi 1', negative_plan[:stations].length == 1)
check('jumlah objek 2 -> 2 objek di ujung-ujung',
      Chiisa::PathArray::Layout.plan(source, straight, 2, opts)[:stations].length == 2)
huge_plan = Chiisa::PathArray::Layout.plan(source, straight, 1000, opts)
check('jumlah objek 1000 -> 1000 stasiun', huge_plan[:stations].length == 1000,
      'spacing ' + mm(huge_plan[:spacing]) + ' mm')

# loop tertutup: 4 edge kotak
puts '--- loop tertutup ---'
c1 = vertex(0, 0, 0)
c2 = vertex(10, 0, 0)
c3 = vertex(10, 10, 0)
c4 = vertex(0, 10, 0)
l1 = FakeEdge.new(c1, c2, (ID[0] += 1))
FakeEdge.new(c2, c3, (ID[0] += 1))
FakeEdge.new(c3, c4, (ID[0] += 1))
FakeEdge.new(c4, c1, (ID[0] += 1))
loop_line = Chiisa::PathArray::PathBuilder.polyline_from_edge(l1, nil)
check('loop tertutup tidak menggantung', !loop_line.nil?, loop_line.nil? ? 'nil' : loop_line.points.length)
check('loop tertutup total 40 in (tidak dobel)', !loop_line.nil? && (loop_line.total - 40.0).abs < 1.0e-9,
      loop_line.nil? ? 'nil' : mm(loop_line.total) + ' mm')

# ---------- 7b. deteksi planar (butuh >= 4 titik) ----------

puts '--- deteksi planar ---'
normal_flat = Chiisa::PathArray::Polyline.detect_normal(
  [PT.call(0, 0, 0), PT.call(10, 0, 0), PT.call(10, 10, 0)]
)
check('path datar 3 titik planar', !normal_flat.nil? && normal_flat.z.abs > 0.9999,
      normal_flat.nil? ? 'nil' : normal_flat.to_a.inspect)

normal_3 = Chiisa::PathArray::Polyline.detect_normal(
  [PT.call(0, 0, 0), PT.call(10, 0, 0), PT.call(10, 10, 3)]
)
check('3 titik SELALU planar (sifat matematika, bukan bug)',
      !normal_3.nil?, normal_3.nil? ? 'nil' : 'normal ' + normal_3.to_a.inspect)

normal_flat4 = Chiisa::PathArray::Polyline.detect_normal(
  [PT.call(0, 0, 0), PT.call(10, 0, 0), PT.call(10, 10, 0), PT.call(20, 10, 0)]
)
check('path datar 4 titik tetap planar',
      !normal_flat4.nil? && normal_flat4.z.abs > 0.9999,
      normal_flat4.nil? ? 'nil' : normal_flat4.to_a.inspect)

normal_3d = Chiisa::PathArray::Polyline.detect_normal(
  [PT.call(0, 0, 0), PT.call(10, 0, 0), PT.call(10, 10, 0), PT.call(20, 10, 5)]
)
check('path 3D 4 titik tidak dianggap planar', normal_3d.nil?,
      normal_3d.nil? ? 'nil' : 'normal ' + normal_3d.to_a.inspect)

normal_slight = Chiisa::PathArray::Polyline.detect_normal(
  [PT.call(0, 0, 0), PT.call(10, 0, 0), PT.call(10, 10, 0), PT.call(20, 10, 0.01)]
)
check('simpangan 0.25 mm masih planar (toleransi 0.5 mm)', !normal_slight.nil?,
      normal_slight.nil? ? 'nil' : 'normal ' + normal_slight.to_a.inspect)

# ---------- 7c. planar vs kolinear ----------
# Path lurus murni itu kolinear -> tidak ada bidang unik -> normal nil,
# plan[:planar] = false. Ini yang dulu bikin Self Test FAIL kalau geometri
# uji tidak terisolasi dari edge user.

puts '--- planar vs kolinear ---'
lurus_poly = Chiisa::PathArray::Polyline.new(
  [PT.call(5, 0, 0), PT.call(5, 5, 0), PT.call(5, 10, 0)],
  [5.0, 5.0], nil
)
check('path lurus kolinear: normal nil', lurus_poly.normal.nil?,
      lurus_poly.normal.inspect)
lurus_plan = Chiisa::PathArray::Layout.plan(source, lurus_poly, 5, opts)
check('path lurus kolinear: plan planar = false',
      !lurus_plan.nil? && lurus_plan[:planar] == false,
      lurus_plan.nil? ? 'nil' : lurus_plan[:planar].inspect)
check('path lurus kolinear: tetap 5 stasiun',
      !lurus_plan.nil? && lurus_plan[:stations].length == 5,
      lurus_plan.nil? ? 'nil' : lurus_plan[:stations].length)
lurus_forward = lurus_plan.nil? ? nil :
                Chiisa::PathArray::Vec.unit(lurus_plan[:stations][2][:delta] *
                                            V3.call(0, 0, 1))
check('path lurus kolinear: objek tetap menghadap +Y',
      !lurus_forward.nil? && lurus_forward.y > 0.9999,
      lurus_forward.nil? ? 'nil' : lurus_forward.to_a.inspect)

# ---------- 7d. mode jarak tetap ----------
# Path `straight` di harness ini panjangnya 10 in (x=5, y=0..10).

puts '--- mode jarak tetap ---'
sp_five = Chiisa::PathArray::Layout.stations_by_spacing(straight, 2.5)
check('jarak 2.5 in -> 5 objek (pas di ujung)', sp_five.length == 5, sp_five.length)
check('jarak 2.5 in: objek terakhir y = 10 in',
      !sp_five.empty? && (sp_five[sp_five.length - 1][:point].y - 10.0).abs < 1.0e-9,
      sp_five.empty? ? 'kosong' : sp_five[sp_five.length - 1][:point].y)

sp_four = Chiisa::PathArray::Layout.stations_by_spacing(straight, 4.0)
check('jarak 4.0 in -> 3 objek', sp_four.length == 3, sp_four.length)
check('jarak 4.0 in: sisa 2 in',
      (Chiisa::PathArray::Layout.leftover_by_spacing(straight, 4.0) - 2.0).abs < 1.0e-9,
      mm(Chiisa::PathArray::Layout.leftover_by_spacing(straight, 4.0)) + ' mm')
check('jarak 12 in (> path) -> 1 objek',
      Chiisa::PathArray::Layout.stations_by_spacing(straight, 12.0).length == 1)
check('jarak 0 ditolak (bukan bagi nol)',
      Chiisa::PathArray::Layout.stations_by_spacing(straight, 0.0).empty?)
check('jarak negatif ditolak',
      Chiisa::PathArray::Layout.stations_by_spacing(straight, -3.0).empty?)

twenty = Chiisa::PathArray::Polyline.new(
  [PT.call(0, 0, 0), PT.call(20, 0, 0)], [20.0], nil
)
check('epsilon: 20 in / (20/3 in) -> 4 objek',
      Chiisa::PathArray::Layout.stations_by_spacing(twenty, 20.0 / 3.0).length == 4,
      Chiisa::PathArray::Layout.stations_by_spacing(twenty, 20.0 / 3.0).length)

spacing_opts = { :axis => 'Z', :attach => 'origin', :flip => false,
                 :mode => 'spacing', :spacing => 4.0 }
sp_plan = Chiisa::PathArray::Layout.plan(source, straight, 1, spacing_opts)
check('plan mode spacing: 3 stasiun',
      !sp_plan.nil? && sp_plan[:stations].length == 3,
      sp_plan.nil? ? 'nil' : sp_plan[:stations].length)
check('plan mode spacing: mode & spacing tercatat',
      !sp_plan.nil? && sp_plan[:mode] == 'spacing' &&
      (sp_plan[:spacing] - 4.0).abs < 1.0e-9,
      sp_plan.nil? ? 'nil' : sp_plan[:mode].to_s + ' / ' + sp_plan[:spacing].to_s)
check('plan mode spacing: leftover 2 in',
      !sp_plan.nil? && (sp_plan[:leftover] - 2.0).abs < 1.0e-9,
      sp_plan.nil? ? 'nil' : sp_plan[:leftover].to_s)
sp_worst = 0.0
if sp_plan
  expected_sp = [0.0, 4.0, 8.0]
  index = 0
  while index < sp_plan[:stations].length
    moved = sp_plan[:stations][index][:delta] * PT.call(0, 0, 0)
    diff = (moved.y - expected_sp[index]).abs
    sp_worst = diff if diff > sp_worst
    index += 1
  end
end
check('plan mode spacing: posisi 0 / 4 / 8 in', sp_worst < 1.0e-9,
      mm(sp_worst) + ' mm')

apply_sp_model = FakeModel.new
apply_sp_source = FakeInstance.new(Geom::Transformation.new, box_bounds,
                                   :parent_entities, apply_sp_model)
apply_sp = Chiisa::PathArray::Apply.run(apply_sp_source, straight, 1, spacing_opts)
check('Apply mode spacing: 2 copy (3 objek total)',
      !apply_sp.nil? && apply_sp[:created].length == 2,
      apply_sp.nil? ? 'nil' : apply_sp[:created].length)
if apply_sp
  semua = [apply_sp_source] + apply_sp[:created]
  expected_sp = [0.0, 4.0, 8.0]
  worst_sp = 0.0
  index = 0
  while index < semua.length
    origin = semua[index].transformation.origin
    diff = (origin.y - expected_sp[index]).abs
    worst_sp = diff if diff > worst_sp
    index += 1
  end
  check('Apply mode spacing: posisi objek 0 / 4 / 8 in', worst_sp < 1.0e-9,
        mm(worst_sp) + ' mm')
end

# ---------- 7e. batas jumlah objek pada mode jarak tetap ----------

puts '--- batas jumlah objek ---'
capped_plan = Chiisa::PathArray::Layout.plan(source, straight, 10,
                                            spacing_opts.merge(:objects => 10))
check('minta 10 objek dipotong ke 3 (batas path)',
      !capped_plan.nil? && capped_plan[:objects] == 3 && capped_plan[:capped] == true,
      capped_plan.nil? ? 'nil' : capped_plan[:objects].to_s)
check('permintaan asli tetap tercatat 10',
      !capped_plan.nil? && capped_plan[:requested] == 10,
      capped_plan.nil? ? 'nil' : capped_plan[:requested].to_s)
check('max_objects dihitung dari panjang path',
      !capped_plan.nil? && capped_plan[:max_objects] == 3,
      capped_plan.nil? ? 'nil' : capped_plan[:max_objects].to_s)

short_plan = Chiisa::PathArray::Layout.plan(source, straight, 2,
                                            spacing_opts.merge(:objects => 2))
check('minta 2 objek -> berhenti di 2 objek',
      !short_plan.nil? && short_plan[:objects] == 2 && short_plan[:capped] == false,
      short_plan.nil? ? 'nil' : short_plan[:objects].to_s)
check('minta 2 objek: objek kedua di 4 in',
      !short_plan.nil? && (short_plan[:stations][1][:point].y - 4.0).abs < 1.0e-9,
      short_plan.nil? ? 'nil' : short_plan[:stations][1][:point].y)

divide_plan = Chiisa::PathArray::Layout.plan(source, straight, 5, opts)
check('bagi rata 5 objek: objects = 5, capped false',
      divide_plan[:objects] == 5 && divide_plan[:capped] == false,
      divide_plan[:objects].to_s)
check('bagi rata 1 objek: 1 stasiun di awal',
      Chiisa::PathArray::Layout.plan(source, straight, 1, opts)[:stations].length == 1)

# ---------- 8. dialog: label dropdown -> kunci ----------
puts '--- dialog (dropdown) ---'
module Chiisa
  module PathArray
    def self.objects_default
      8
    end
    def self.wanted_default
      0
    end
    def self.axis_pref
      'Z'
    end
    def self.attach_pref
      'origin'
    end
    def self.mode_pref
      'divide'
    end
    def self.spacing_default
      100.0
    end
  end
end
require File.join(ROOT, 'tool.rb')

dialog = Chiisa::PathArray::Tool.new
check('label default = Origin group', dialog.send(:attach_label) == 'Origin group',
      dialog.send(:attach_label))
check('label alas bbox', dialog.send(:attach_label, 'bbox_bottom') == 'Alas bbox',
      dialog.send(:attach_label, 'bbox_bottom'))
check('pilih Alas bbox -> bbox_bottom',
      dialog.send(:attach_from_label, 'Alas bbox') == 'bbox_bottom')
check('pilih Tengah bbox -> bbox_center',
      dialog.send(:attach_from_label, 'Tengah bbox') == 'bbox_center')
check('pilih Origin group -> origin',
      dialog.send(:attach_from_label, 'Origin group') == 'origin')
check('kunci mentah tetap diterima',
      dialog.send(:attach_from_label, 'bbox_center') == 'bbox_center')
check('pilihan kosong tidak mengubah', dialog.send(:attach_from_label, '') == 'origin')
check('urutan dropdown sumbu', Chiisa::PathArray::AXIS_KEYS.join('|') == 'X|Y|Z',
      Chiisa::PathArray::AXIS_KEYS.join('|'))
check('tiga label titik tempel', Chiisa::PathArray::Tool::ATTACH_LABELS.length == 3,
      Chiisa::PathArray::Tool::ATTACH_LABELS.values.join(' / '))
check('label mode default = bagi rata',
      dialog.send(:mode_label) == 'Bagi rata (panjang path / N)',
      dialog.send(:mode_label))
check('pilih Jarak tetap -> spacing',
      dialog.send(:mode_from_label, 'Jarak tetap (ketik sendiri)') == 'spacing')
check('pilih Bagi rata -> divide',
      dialog.send(:mode_from_label, 'Bagi rata (panjang path / N)') == 'divide')
check('label mode tak dikenal tidak mengubah', dialog.send(:mode_from_label, 'xxx') == 'divide')
check('dua mode terdaftar', Chiisa::PathArray::MODE_KEYS.join('|') == 'divide|spacing',
      Chiisa::PathArray::MODE_KEYS.join('|'))

dialog.instance_variable_set(:@polyline, straight)
dialog.instance_variable_set(:@mode, 'spacing')
dialog.instance_variable_set(:@wanted, 0)
dialog.instance_variable_set(:@spacing_mm, 101.6) # 4 in
check('expected_count spacing 4 in (auto) = 3',
      dialog.send(:expected_count) == 3, dialog.send(:expected_count))
dialog.instance_variable_set(:@spacing_mm, 50.8) # 2 in
check('expected_count spacing 2 in (auto) = 6',
      dialog.send(:expected_count) == 6, dialog.send(:expected_count))
dialog.instance_variable_set(:@wanted, 2)
check('expected_count spacing 2 in, minta 2 = 2',
      dialog.send(:expected_count) == 2, dialog.send(:expected_count))
dialog.instance_variable_set(:@wanted, 50)
check('expected_count spacing 2 in, minta 50 dipotong ke 6',
      dialog.send(:expected_count) == 6, dialog.send(:expected_count))
dialog.instance_variable_set(:@mode, 'divide')
dialog.instance_variable_set(:@objects, 8)
check('expected_count bagi rata 8 objek = 8', dialog.send(:expected_count) == 8,
      dialog.send(:expected_count))
dialog.instance_variable_set(:@objects, 1)
check('expected_count bagi rata 1 objek = 1', dialog.send(:expected_count) == 1,
      dialog.send(:expected_count))

# smoke test refresh_plan: menangkap sisa nama variabel lama (@count)
dialog.instance_variable_set(:@source, source)
dialog.instance_variable_set(:@polyline, straight)
dialog.instance_variable_set(:@mode, 'divide')
dialog.instance_variable_set(:@objects, 5)
dialog.send(:refresh_plan)
check('refresh_plan mode bagi rata memakai 5 objek',
      !dialog.instance_variable_get(:@plan).nil? &&
      dialog.instance_variable_get(:@plan)[:objects] == 5,
      dialog.instance_variable_get(:@plan).nil? ? 'nil' :
        dialog.instance_variable_get(:@plan)[:objects].to_s)

dialog.instance_variable_set(:@mode, 'spacing')
dialog.instance_variable_set(:@spacing_mm, 101.6) # 4 in
dialog.instance_variable_set(:@wanted, 2)
dialog.send(:refresh_plan)
check('refresh_plan mode jarak tetap memakai 2 objek',
      !dialog.instance_variable_get(:@plan).nil? &&
      dialog.instance_variable_get(:@plan)[:objects] == 2,
      dialog.instance_variable_get(:@plan).nil? ? 'nil' :
        dialog.instance_variable_get(:@plan)[:objects].to_s)

# ---------- 8b. HTML dialog dibangun dengan nilai yang benar ----------

puts '--- HTML dialog ---'
require File.join(ROOT, 'dialog.rb')

check('SettingsDialog ada', defined?(Chiisa::PathArray::SettingsDialog) ? true : false)

settings = Chiisa::PathArray::SettingsDialog.new(
  :mode => 'spacing', :objects => 6, :wanted => 4, :spacing_mm => 101.6,
  :axis => 'Y', :attach => 'bbox_bottom', :path_mm => 1000.0
)
html = settings.send(:html)
check('HTML memuat panjang path', html.include?('var PATH_MM = 1000.0000'))
check('HTML memuat jumlah objek', html.include?('elObjects.value = 6;'))
check('HTML memuat jarak mm', html.include?('elSpacing.value = 101.6000;'))
check('HTML memuat jumlah objek diinginkan', html.include?('elWanted.value = 4;'))
check('HTML mode tersuntik', html.include?("var mode = 'spacing';"))
check('HTML sumbu tersuntik', html.include?("document.getElementById('axis').value = 'Y';"))
check('HTML titik tempel tersuntik',
      html.include?("document.getElementById('attach').value = 'bbox_bottom';"))
check('HTML tidak menyisakan placeholder',
      !html.include?('__PATH__') && !html.include?('__MODE__') &&
      !html.include?('__OBJECTS__') && !html.include?('__WANTED__'))
check('HTML punya dua tombol mode',
      html.include?('bDiv') && html.include?('bSp'))
check('HTML punya callback apply & cancel',
      html.include?('sketchup.apply') && html.include?('sketchup.cancel'))

kosong = Chiisa::PathArray::SettingsDialog.new(
  :mode => 'divide', :objects => 3, :wanted => 0, :spacing_mm => 100.0,
  :axis => 'Z', :attach => 'origin', :path_mm => 50.0
)
check('wanted kosong -> string kosong di JS',
      kosong.send(:html).include?("elWanted.value = '';"))

# ---------- 9. jalankan Self Test plugin apa adanya ----------# Ini penjaga utama: kode assertion yang dipakai user di SketchUp
# (selftest.rb -> math_tests) dieksekusi di sini juga, jadi assertion yang
# cuma "hidup di SketchUp" tidak bisa lolos diam-diam lagi.

puts '--- self test plugin (math_tests apa adanya) ---'
require File.join(ROOT, 'selftest.rb')

st = Chiisa::PathArray::Selftest
st.instance_variable_set(:@lines, [])
st.instance_variable_set(:@failed, 0)
begin
  st.math_tests
  st_lines = st.instance_variable_get(:@lines) || []
  st_failed = st.instance_variable_get(:@failed).to_i
  st_lines.each { |line| puts '    ' + line }
  check('semua assertion Self Test matematika lulus', st_failed.zero?,
        st_failed.to_s + ' gagal dari ' + (st_lines.length - 1).to_s + ' assertion')
rescue StandardError => error
  check('semua assertion Self Test matematika lulus', false,
        error.class.to_s + ': ' + error.message.to_s)
end

# ---------- 10. load smoke test: loader + main.rb ----------
# Menangkap typo yang hanya muncul saat plugin di-load SketchUp
# (contoh nyata: `File.Join` -> NoMethodError saat startup).

puts '--- load smoke test ---'
begin
  require File.join(ROOT, '..', 'chiisa_patharray.rb')
  check('loader chiisa_patharray.rb bisa di-load', true)
rescue StandardError => error
  check('loader chiisa_patharray.rb bisa di-load', false,
        error.class.to_s + ': ' + error.message.to_s)
end

begin
  require File.join(ROOT, 'main.rb')
  check('main.rb bisa di-load (menu + toolbar)', true)
  check('VERSION_TEXT = 0.2.1', Chiisa::PathArray::VERSION_TEXT == '0.2.1',
        Chiisa::PathArray::VERSION_TEXT)
  about = ''
  begin
    about = Chiisa::PathArray.about_text.to_s
  rescue StandardError => error
    about = ''
    check('about_text bisa dibangun', false, error.class.to_s + ': ' + error.message.to_s)
  end
  check('about_text menyebut dua mode',
        about.include?('Bagi rata') && about.include?('Jarak tetap'))
  check('menu Extensions terdaftar',
        UI.menu('Extensions').items.length > 0,
        UI.menu('Extensions').items.length)
rescue StandardError => error
  check('main.rb bisa di-load (menu + toolbar)', false,
        error.class.to_s + ': ' + error.message.to_s)
end

puts ''
puts format('HASIL: %d PASS, %d FAIL', $pass, $fail)
exit($fail.zero? ? 0 : 1)