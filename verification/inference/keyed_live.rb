# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "keyed_cells"
require_relative "keyed_cases"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/options.rb"
  source = KeyedCases::SOURCE
  if ENV["CLIENTS"]
    source = source.sub(/end\s*\z/, <<~APP)
      def run
        conditional("str")
      end
      def number
        conditional(0)
      end
      def second
        other("s")
      end
    end
    APP
  end
  File.write(File.join(root,path),source)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  file = File.join(root,"sig/sigfactory/options.rbs")
  raw = File.read(file)
  snapshot = lambda do |text|
    File.write(file,text)
    pjt = Shop.project(root)
    pjt.returning_nil(true)
    {bodies:pjt.results([path]).map { _1.to_h.slice(:name,:body) },calls:pjt.calls([path]).map(&:to_h),diagnostics:pjt.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:pjt.failed.keys}
  end
  before = snapshot.call(raw)
  puts JSON.generate(raw:,before:)
  candidate = raw.dup
  evidence = []
  Prism.parse(source).value.statements.body.first.body.body.each do |fn|
    proof = KeyedCells.infer(source,fn,polymorphic:!!ENV["POLY"])
    next unless proof
    evidence << proof
    types = proof[:normal]
    result = types.one? ? types.first : "(#{types.join(" | ")})"
    if proof[:variables].empty?
      candidate.sub!(/(def #{fn.name}: .* -> )untyped$/) { $1+result }
    else
      if ENV["PARTIAL"] && proof[:normal] == ["X"]
        candidate.sub!(/(def #{fn.name}: .* -> ).*$/) { $1+"untyped" } or raise
        next
      end
      param = proof[:variables].first
      candidate.sub!(/(def #{fn.name}: )\(untyped #{param}\)( .* -> ).*$/) { $1+"[X] (X #{param})"+$2+result } or raise
    end
  end
  if ENV["CLIENTS"]
    methods = Prism.parse(source).value.statements.body.first.body.body
    methods.each do |fn|
      next unless fn.body.body.one?
      call = fn.body.body.first
      next unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
      fact = evidence.find { _1[:name] == call.name } or next
      dispatch = before[:calls].select { _1[:name].to_s == call.name.to_s && _1[:line] == call.message_loc.start_line }
      raise unless dispatch.one? && dispatch.first[:reached] == ["::Options##{call.name}"]
      arg = KeyedCells.scalar(call.arguments.arguments.first,[]) or next
      types = fact[:normal].flat_map { _1 == "X" ? arg : [_1] }.uniq.sort
      result = types.one? ? types.first : "(#{types.join(" | ")})"
      result = "untyped" if fact[:normal] == ["X"] && !ENV["SITE"]
      candidate.sub!(/(def #{fn.name}: .* -> ).*$/) { $1+result } or raise
    end
  end
  RBS::Parser.parse_signature(candidate)
  puts JSON.generate(candidate:,evidence:,after:snapshot.call(candidate))
  raise unless snapshot.call(raw) == before
end
