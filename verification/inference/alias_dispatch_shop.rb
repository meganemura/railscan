# frozen_string_literal: true

require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  path = "#{root}/app/services"
  sources = {
    "parcel_relay" => <<~SRC,
      class ParcelRelay
        def run(flag)
          a = [1]
          b = [1]
          c = route(a, b, flag)
          c << :outside
          a
        end
        private
        def route(a, b, flag) = flag ? select_cell(a, b, false) : b
        def select_cell(a, b, flag) = flag ? route(a, b, false) : b
      end
    SRC
    "parcel_child" => <<~SRC,
      class ParcelChild < ParcelRelay
        private
        def route(a, b, flag) = a
      end
    SRC
    "parcel_leaf" => <<~SRC
      class ParcelLeaf < ParcelRelay
        private
        def select_cell(a, b, flag) = a
      end
    SRC
  }
  scope = Module.new
  sources.each do |file, source|
    File.write("#{path}/#{file}.rb", source)
    scope.module_eval(source)
  end
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
  reader = regenerate(root)
  _, methods = CombinedParameters.read(root)
  names = %w[route select_cell]
  p methods.select { names.include?(_1.name) }.map { [_1.owner, _1.name, _1.callers, _1.open] }
  files = ["app/services/parcel_relay.rb"]
  calls = reader.calls(files).select { names.include?(_1.name) }
  raise unless calls.size == 3
  p calls.map { [_1.line, _1.name, _1.kind, _1.reached] }
  diagnostics = reader.call_files(files).map { _1.fetch("diagnostics") }
  p diagnostics
  actual = [scope::ParcelRelay, scope::ParcelChild, scope::ParcelLeaf].map do |klass|
    [false, true].map { |flag| klass.new.run(flag).include?(:outside) }
  end
  p actual
  raise unless actual == [[false, false], [true, true], [false, true]]
end
