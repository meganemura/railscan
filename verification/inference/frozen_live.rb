# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "frozen_paths"
program = +<<~'APP'
  class Cell
    def initialize(code:, value:)
      @fields = {}
      @fields[:id] = code
      @fields[:data] = value
      @fields.freeze
    end
    def id
      fields.fetch(:id)
    end
    def data
      fields.fetch(:data)
    end
    attr_reader :fields
  end
APP
caller_source = +<<~'APP'
  class Client
    def first
      Cell.new(code: 1, value: "yes").data
    end
    def second
      Cell.new(code: "two", value: 2).data
    end
  end
APP
if ENV["OPTIONAL"]
  program.sub!("code:, value:", "code:, value: nil")
  program.sub!("@fields[:data] = value", "@fields[:data] = value if value")
end
r = FrozenGateway.relation(program) or raise
if ENV["HOP"]
  caller_source = caller_source.gsub(/\)\.data/, ")")
    .sub("class Client", "class Client\n  def left = first.data\n  def right = second.data")
end
if ENV["ABSENT"]
  raise unless ENV["OPTIONAL"]
  caller_source.sub!(%q{code: 1, value: "yes"}, "code: 1")
  caller_source.sub!("value: 2", "value: false")
end
program << caller_source

proofs = FrozenPaths.observe(caller_source,r)
puts JSON.generate(r.merge(proofs:))
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"sample.gemspec"),"Gem::Specification.new { |s| s.name = 'sample' }")
  File.write(File.join(root,"lib/sample.rb"),program)
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  base,client = %w[cell client].map { File.read(File.join(root,"sig/sigfactory/#{_1}.rbs")) }
  original = client
  candidate = base
  6.times do |index|
    projected = client
    Probe.project(program,rbs:candidate+"\n"+client,facts:Shop.facts,app:Shop.app_signatures) do |project|
      bodies = project.results.to_h { [_1.name,_1.body] }
      if index.positive?
        projected = client.gsub(/(def (\w+): .* -> )untyped$/) do |original|
          proof = proofs.fetch($2.to_sym)
          type = bodies.fetch($2)
          next original unless %i[present record].include?(proof[:kind])
          head = $1
          type&.match?(/\A(?:::Cell\[::\w+, ::\w+\]|::\w+)\z/) ? head + type : original
        end
      end
      puts JSON.generate(candidate:,client:,bodies:,diagnostics:project.diagnostics.map { |d,_| [d.line,d.message] })
    end
    break if index.positive? && projected == client
    raise "no convergence" if index == 5
    client = projected
    client = client.gsub(/ -> ::Cell$/, " -> untyped") if index.zero?
    candidate = FrozenGateway.emit(r,storage: :partial)
  end
  # Erase only the internal instance arguments before restoring the public class.
  public_client = client.gsub(/ -> ::Cell\[::\w+, ::\w+\]$/, " -> ::Cell")
  original.lines.zip(public_client.lines).each do |old, line|
    raise "changed an existing type" unless old == line || old.end_with?(" -> untyped\n")
  end
  Probe.project(program,rbs:base+"\n"+public_client,facts:Shop.facts,app:Shop.app_signatures) do |project|
    puts JSON.generate(public_client:,diagnostics:project.diagnostics.map { |d,_| [d.line,d.message] })
  end
end
