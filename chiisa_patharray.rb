# encoding: UTF-8
# Chiisa Path Array - array objek sepanjang path.
# Loader utama. Semua logika ada di folder chiisa_patharray/.

require 'sketchup.rb'
require 'extensions.rb'

module Chiisa
  module PathArray
    PLUGIN_ROOT = File.dirname(File.expand_path(__FILE__))
    MAIN_FILE   = File.join(PLUGIN_ROOT, 'chiisa_patharray', 'main.rb')

    unless file_loaded?(__FILE__)
      extension = SketchupExtension.new('Chiisa Path Array', MAIN_FILE)
      extension.description = 'Array objek sepanjang path: jarak bagi rata ' \
                              '(jumlah objek) atau jarak tetap, orientasi ' \
                              'mengikuti arah (tangent) path.'
      extension.version     = '0.2.1'
      extension.creator     = 'Chiisa'
      extension.copyright   = '2026'
      Sketchup.register_extension(extension, true)
      file_loaded(__FILE__)
    end
  end
end
