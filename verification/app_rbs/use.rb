# frozen_string_literal: true
require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "steep"
require "tmpdir"
require "fileutils"
require "json"
require "digest"
root, overlay, tsv, output = ARGV
raise unless Digest::SHA256.file("#{root}/sig/sigfactory/tracking/shipment.rbs").hexdigest == "be2da19aa042c2e4bda4ebead475fcb27bab9c2a6bc6b66c7fb69db0e18165cc"
raise unless Digest::SHA256.file("#{root}/sig/sigfactory/factory_bot/syntax/methods.rbs").hexdigest == "506d6ec1bf6f4353fdb78550a21ad28b228068454993334f5d8bfd28916ddf7c"
records = []
Dir.mktmpdir do |dir|
  FileUtils.cp_r("#{root}/sig",dir)
  facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
  File.write("#{dir}/Steepfile", Sigfactory::Steepfile.with_libraries(File.read("#{root}/Steepfile"),facts.fetch("libraries").fetch("loaded"),{}))
  Dir.mkdir("#{dir}/app")
  body = File.read(File.join(__dir__,"shipment.rb"))[/^class ShipmentRead.*?^end/m]
  File.write("#{dir}/app/use.rb",body)
  File.write("#{dir}/sig/probe.rbs", <<~RBS)
    class ShipmentRead
      include ::FactoryBot::Syntax::Methods
      def consume: (untyped) -> untyped
      def probe: () -> untyped
    end
  RBS
  path = "#{dir}/sig/sigfactory/factory_bot/syntax/methods.rbs"
  model = nil
  5.times do |stage|
    if stage == 1
      raise unless system(RbConfig.ruby,overlay,dir,tsv)
    elsif stage == 2
      text = File.read(path)
      text.sub!(/  def create: .*?(?=\n  def create_list:)/m, <<~RBS.chomp.lines.map { |l| "  " + l }.join)
        def create: (:shipment) -> ::Tracking::Shipment
          | (untyped name, *untyped traits_and_overrides) ?{ (untyped) -> untyped } -> untyped
      RBS
      File.write(path,text)
    elsif stage == 3
      signature = File.read(path).sub("def create: (:shipment) -> ::Tracking::Shipment", "def create: (:shipment) -> ::Tracking::Shipment\n    | (:shipment) { (untyped) -> untyped } -> (::Tracking::Shipment & ::Tracking::Shipment::_Unsaved)")
      File.write(path,signature)
      model = "#{dir}/sig/sigfactory/tracking/shipment.rbs"
      text = File.read(model)
      raise unless text.sub!(/^(  def self\.find_by!: .+ -> )::Tracking::Shipment$/) { "#{$1}(::Tracking::Shipment & ::Tracking::Shipment::_Unsaved)" }
      File.write(model,text)
    elsif stage == 4
      File.write(path,File.read(path).gsub("(::Tracking::Shipment & ::Tracking::Shipment::_Unsaved)","untyped"))
      File.write(model,File.read(model).sub(/^(  def self\.find_by!: .+ -> ).+$/) { "#{$1}untyped" })
    end
    [Sigfactory::Project,Sigfactory::ScarpProject].each do |backend|
      calls = backend.new(dir).calls(["app/use.rb"])
      types = calls.select { _1.name == "consume" }.map { _1.arguments.first.last }
      p [stage,backend,types]
      records << types
    end
  end
end
File.write(output,JSON.generate(records))
