# encoding: UTF-8
# Stub minimal Geom + Sketchup supaya layout.rb & path.rb bisa dijalankan
# di Ruby asli (di luar SketchUp) untuk uji logika.
# Konvensi: transformasi = matriks 4x4, titik sebagai kolom (p' = M * p),
# A * B artinya B dikerjakan dulu lalu A. Ini sama dengan SketchUp.

module Geom
  class Vector3d
    attr_reader :x, :y, :z
    def initialize(x = 0.0, y = 0.0, z = 0.0)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end
    def length
      Math.sqrt(@x * @x + @y * @y + @z * @z)
    end
    def dot(other)
      @x * other.x + @y * other.y + @z * other.z
    end
    def to_a
      [@x, @y, @z]
    end
    def inspect
      format('V(%.6f, %.6f, %.6f)', @x, @y, @z)
    end
  end

  class Point3d
    attr_reader :x, :y, :z
    def initialize(x = 0.0, y = 0.0, z = 0.0)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end
    def distance(other)
      Math.sqrt((@x - other.x)**2 + (@y - other.y)**2 + (@z - other.z)**2)
    end
    def to_a
      [@x, @y, @z]
    end
    def inspect
      format('P(%.6f, %.6f, %.6f)', @x, @y, @z)
    end
  end

  class Transformation
    attr_reader :m

    def initialize(matrix = nil)
      @m = matrix || [[1.0, 0.0, 0.0, 0.0],
                      [0.0, 1.0, 0.0, 0.0],
                      [0.0, 0.0, 1.0, 0.0],
                      [0.0, 0.0, 0.0, 1.0]]
    end

    def self.rotation(point, axis, angle)
      len = Math.sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z)
      raise ArgumentError, 'axis nol' if len < 1.0e-12
      ux = axis.x / len
      uy = axis.y / len
      uz = axis.z / len
      c = Math.cos(angle.to_f)
      s = Math.sin(angle.to_f)
      t = 1.0 - c
      rot = [[t * ux * ux + c,      t * ux * uy - s * uz, t * ux * uz + s * uy, 0.0],
             [t * ux * uy + s * uz, t * uy * uy + c,      t * uy * uz - s * ux, 0.0],
             [t * ux * uz - s * uy, t * uy * uz + s * ux, t * uz * uz + c,      0.0],
             [0.0, 0.0, 0.0, 1.0]]
      to_origin = translation(Point3d.new(-point.x, -point.y, -point.z))
      back = translation(Point3d.new(point.x, point.y, point.z))
      back * Transformation.new(rot) * to_origin
    end

    def self.translation(point)
      Transformation.new([[1.0, 0.0, 0.0, point.x],
                          [0.0, 1.0, 0.0, point.y],
                          [0.0, 0.0, 1.0, point.z],
                          [0.0, 0.0, 0.0, 1.0]])
    end

    def origin
      Point3d.new(@m[0][3], @m[1][3], @m[2][3])
    end

    def *(other)
      if other.is_a?(Transformation)
        transform_matrix(other.m)
      elsif other.is_a?(Point3d)
        transform_point(other)
      elsif other.is_a?(Vector3d)
        transform_vector(other)
      else
        raise ArgumentError, 'tipe tidak didukung: ' + other.class.to_s
      end
    end

    def transform_matrix(n)
      out = [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0],
             [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
      row = 0
      while row < 4
        col = 0
        while col < 4
          sum = 0.0
          k = 0
          while k < 4
            sum += @m[row][k] * n[k][col]
            k += 1
          end
          out[row][col] = sum
          col += 1
        end
        row += 1
      end
      Transformation.new(out)
    end

    def transform_point(point)
      Point3d.new(
        @m[0][0] * point.x + @m[0][1] * point.y + @m[0][2] * point.z + @m[0][3],
        @m[1][0] * point.x + @m[1][1] * point.y + @m[1][2] * point.z + @m[1][3],
        @m[2][0] * point.x + @m[2][1] * point.y + @m[2][2] * point.z + @m[2][3]
      )
    end

    def transform_vector(vector)
      Vector3d.new(
        @m[0][0] * vector.x + @m[0][1] * vector.y + @m[0][2] * vector.z,
        @m[1][0] * vector.x + @m[1][1] * vector.y + @m[1][2] * vector.z,
        @m[2][0] * vector.x + @m[2][1] * vector.y + @m[2][2] * vector.z
      )
    end
  end
end

module Sketchup
  # hanya nama kelas; dipakai PathArray.instance? saat runtime
  class Group; end
  class ComponentInstance; end
  class Edge; end
  class Vertex; end

  def self.active_model
    nil
  end

  def self.read_default(_section, _name, default = nil)
    default
  end

  def self.write_default(_section, _name, _value)
    true
  end

  def self.status_text=(_text)
    true
  end

  def self.register_extension(_extension, _load_now = false)
    true
  end
end

# SketchUp menambahkan file_loaded?/file_loaded sebagai method global
# (dipakai loader & main.rb), bukan method di modul Sketchup.
module Kernel
  def file_loaded?(_path)
    false
  end

  def file_loaded(_path)
    true
  end
end

# Stub SketchupExtension supaya loader plugin bisa di-require di luar SketchUp.
class SketchupExtension
  attr_accessor :description, :version, :creator, :copyright

  def initialize(_name = nil, _path = nil)
    @description = ''
    @version = ''
  end
end

# Stub UI secukupnya untuk load-smoke-test main.rb (menu + toolbar).
module UI
  class Command
    attr_accessor :small_icon, :large_icon, :tooltip, :status_bar_text, :menu_text

    def initialize(_name = nil, &block)
      @block = block
    end

    def call
      @block.call if @block
    end
  end

  class Menu
    attr_reader :items

    def initialize(_name = nil)
      @items = []
    end

    def add_item(item = nil, &_block)
      @items << item
      item
    end

    def add_separator
      true
    end

    def add_submenu(name)
      submenu = UI::Menu.new(name)
      @items << submenu
      submenu
    end
  end

  class Toolbar
    attr_reader :items

    def initialize(_name = nil)
      @items = []
    end

    def add_item(item)
      @items << item
      item
    end

    def restore
      true
    end
  end

  def self.menu(name = 'Extensions')
    @menus ||= {}
    @menus[name] ||= UI::Menu.new(name)
  end

  def self.messagebox(_text, _type = 0)
    1
  end

  def self.beep
    true
  end
end
