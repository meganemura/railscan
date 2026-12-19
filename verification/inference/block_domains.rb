# frozen_string_literal: true

# Research-only extension to 1524/a8ab91b1. Takes a fresh directory.
require "fileutils"
require_relative "record_domains"
require_relative "generated_domains"
require_relative "normal_domains"
require_relative "input_profiles"
require_relative "external_inputs"
require_relative "guard_interfaces"
require File.expand_path("verification/derive/inventory")

class BlockDomains
  include RecordDomains
  include GeneratedDomains
  include NormalDomains
  include InputProfiles
  include ExternalInputs
  include GuardInterfaces
  attr_reader :rows, :changes, :deps

  def initialize(root, source)
    @rows = Inventory.measure(root,source)
    @changes = Hash.new { |h,k| h[k] = [] }
    @deps = []
    @root = root
    @source = source
  end

  def change(row,loc,type,rule,dependencies)
    return unless loc && ["untyped","?{ (?) -> untyped }",""].include?(loc.source)
    id = [row[:key],loc.start_pos,loc.end_pos]
    raise "incompatible replacements" if deps.any? { _1[:id] == id }
    changes[row[:file]] << [loc.start_pos,loc.end_pos,loc.source,type]
    deps << {id:, source: row[:sha], rule:, type:, dependencies:}
  end

  def param(row,i)
    mt = row[:member].overloads.first.method_type
    f = mt.type
    [*f.required_positionals,*f.optional_positionals,f.rest_positionals,*f.trailing_positionals,
     *f.required_keywords.values,*f.optional_keywords.values,f.rest_keywords].compact.fetch(i).type.location
  end

  def member(row,name)
    rows.find { _1[:key] == [row[:key][0],:instance,name.to_sym] }
  end

  # An optional transform of a numeric reduction. An absent block returns
  # the accumulator. When present the caller chooses the result variable.
  def reduction(r)
    return unless r[:block] && r[:params].size == 5
    rest,kw,flag,keys,blk = r[:params]
    return unless rest.match?(/\A\*\w+\z/) && keys.match?(/\A\*\*\w+\z/) && kw.match?(/\A\w+:\z/) &&
                  flag.match?(/\A\w+: false\z/) && blk.match?(/\A&\w+\z/)
    b = blk.delete_prefix("&")
    head, tail = r[:body].lines.map(&:strip)
    m = /\A(\w+) = (\w+)\((\w+)\) \+ (\w+)\.sum \+ (\w+)\.values\.sum \+ \((\w+) \? \d+ : \d+\)\z/.match(head)
    return unless m && r[:body].lines.size == 2 && tail == "#{b} ? #{b}.call(#{m[1]}) : #{m[1]}"
    return unless ["#{m[3]}:","*#{m[4]}","**#{m[5]}","#{m[6]}: false"] == [kw,rest,keys,flag]
    basis = member(r,m[2])
    return unless basis && basis[:types] == ["untyped","::Integer"]
    mt = r[:member].overloads.first.method_type
    return unless mt.type_params.empty? && mt.block&.location&.source == "?{ (?) -> untyped }" &&
                  r[:types] == ["untyped","untyped","bool","untyped","untyped","untyped"]
    evidence = [basis[:key],basis[:sha],"all supplied additive inputs are Integer; stock sum, +, Hash#values",
                "ordinary optional block; no non-local control transfer"]
    [0,3].each { change(r,param(r,_1),"::Integer","additive input",evidence) }
    if basis[:body].match?(/\b#{Regexp.escape(basis[:params].first)} == :\w+/)
      evidence = evidence + ["symbol discriminator profile"]
      change(basis,param(basis,0),"::Symbol","comparison",evidence)
      change(r,param(r,1),"::Symbol","callee input",evidence)
    end
    changes[r[:file]] << [mt.location.start_pos,mt.location.start_pos,"","[A] "]
    domain = ENV["EXACT_SUM"] ? "::Integer" : "::Numeric"
    change(r,mt.block.location,"?{ (#{domain}) -> A }","transform",evidence)
    change(r,mt.type.return_type.location,"(#{domain} | A)","normal exits",evidence)
  end

  def run(out)
    raise if File.exist?(out)
    rows.each { reduction(_1) }
    record_flows unless ENV["NO_RECORDS"]
    generated_flows
    normal_flows
    profiles unless ENV["NO_PROFILES"]
    guard_interfaces unless ENV["NO_GUARDS"]
    FileUtils.mkdir_p(out)
    dest = "#{out}/sig"
    FileUtils.cp_r(@source,dest)
    changes.each do |file,edits|
      text = File.read("#{dest}/#{file}")
      edits.sort.reverse_each do |a,b,expected,new_type|
        raise unless text[a...b] == expected
        text[a...b] = new_type
      end
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/#{file}",text)
    end
    cable_declarations(dest)
    emit_guards(dest)
    after = Inventory.measure(@root,dest)
    rows.zip(after).each do |a,b|
      raise unless a.values_at(:sha,:key,:slots,:site) == b.values_at(:sha,:key,:slots,:site)
      a[:types].zip(b[:types]).each { |x,y| raise if Inventory.concrete?(x) && x != y }
      next unless b[:block] && b[:types][-2] != "untyped"
      block = b[:member].overloads.first.method_type.block.location.source
      raise unless Inventory.concrete?(block)
      b[:types][-2] = block
    end
    summary = [rows,after].map { Inventory.summary(_1) }
    p summary
    File.write("#{out}/proof.json",JSON.pretty_generate({conditional: true, verified: false, summary:, deps:,
      premise: "1524 plan holds, stable boot and ordinary dispatch, inputs satisfy documented profiles",
      invalidate: "rebuild from baseline if any source, upstream plan, input profile or API changes",
      rows: after.map { _1.except(:node,:member) }}))
  end
end

BlockDomains.new(ARGV.fetch(0),ARGV.fetch(1)).run(ARGV.fetch(2)) if $PROGRAM_NAME == __FILE__
