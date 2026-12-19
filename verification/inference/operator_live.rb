# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "operator_gateway"
program = <<~'APP'
  class Token
  end
  class Query
    OPS = [%i[equals eq ==], %i[before lt <]].freeze
    OPS.each do |(name, code, other)|
      define_method(name) do |rhs|
        combine(code, rhs)
      end
      alias_method other, name
    end
    def combine(code, rhs)
      Token.new
    end
    def equal_query
      self == "x"
    end
    def earlier
      self < "x"
    end
  end
APP
# Only this synthetic fixture is executed. Derivation reads the generated
# results from a separate plain project that never runs the source.
scope = Module.new
scope.module_eval(program,"lib/query.rb",1)
klass = scope::Query
if ENV["OVERRIDE"]
  klass.class_eval("def combine(*) = false", "replacement.rb",1)
end
lookup = klass.instance_methods(false).sort.to_h do |name|
  method = klass.instance_method(name)
  raise unless method.owner == klass
  [name, method.source_location&.first == "lib/query.rb" ? [method.original_name,method.source_location.last,method.arity] : nil]
end
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"gateway.gemspec"),"Gem::Specification.new { |s| s.name = 'gateway' }")
  File.write(File.join(root,"lib/query.rb"),program)
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  rows = JSON.parse(File.read(File.join(root,".sigfactory/results.json"))).fetch("methods")
  puts JSON.generate(rows)
  signatures = rows.select { _1["owner"] == "::Query" }.to_h { [_1["name"],_1["type"]] }
  candidates = %i[equal_query earlier].filter_map do |caller_name|
    record = OperatorGateway.infer(program,"Query",caller_name,lookup,signatures) or next
    raise unless klass.new.public_send(caller_name).instance_of?(scope::Token)
    record
  end
  puts JSON.generate(candidates)
  rbs = %w[token query].map { File.read(File.join(root,"sig/sigfactory/#{_1}.rbs")) }.join("\n")
  derived = rbs.dup
  candidates.each do |row|
    raise unless derived.sub!(/(def #{row[:caller]}: .* -> )untyped$/) { "#{$1}#{row[:result]}" }
    head = "class ::#{row[:host]}"
    entry = "  def `#{row[:selector]}`: (untyped) ?{ (?) -> untyped } -> #{row[:result]}"
    raise unless derived.sub!(head) { "#{head}\n#{entry}" }
  end
  notes = candidates.to_h do |item|
    line = item.fetch(:line)
    raise unless program.lines.fetch(line - 1).match?(/do \|rhs\|$/)
    [line, "::#{item.fetch(:host)}"]
  end
  noted = Sigfactory::Implements.noted(program,notes)
  [[rbs,program],[derived,program],[derived,noted]].each do |candidate,source|
    RBS::Parser.parse_signature(candidate)
    Probe.project(source, rbs:candidate, facts:Shop.facts, app:Shop.app_signatures) do |project|
      types = project.results.select { _1.owner == "::Query" }.to_h { [_1.name,_1.body] }
      puts JSON.generate(notes:source == program ? {} : notes,rbs:candidate,types:,diagnostics:project.diagnostics.map { |d,_| [d.line,d.message] })
    end
  end
  raise unless candidates.size == (ENV["OVERRIDE"] ? 0 : 2)
end
