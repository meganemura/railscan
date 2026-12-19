# frozen_string_literal: true
require_relative "bridge133"
require_relative "data_owner"
require "open3"
root,prior,out = ARGV
raise unless system(RbConfig.ruby,"#{__dir__}/namespace_audit.rb",root,"#{prior}/candidate.rbs",out)
ledger = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
File.write("#{out}/binding.json",JSON.generate(DataOwner.bind(root,rows)))
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == ledger.map(&:first)
file = "#{out}/assembled.rbs"
members = {}
RBS::Parser.parse_signature(File.read(file)).last.each do |d|
  next if RBS::AST::Declarations::Interface === d
  d.members.each do |m|
    k = [d.name.to_s,m.kind.to_s,m.name.to_s]
    raise if members.key?(k) || !m.overloads.one?
    members[k] = m
  end
end
counts = rows.map { _1[:key] }.tally
named = []
groups = rows.map do |r|
  k = r[:key]
  init = k[1]=="instance" && k.last=="initialize"
  m = members.delete(k)
  decoded = []
  if m
    raise unless counts[k] == 1
    sig = m.overloads.first.method_type
    f = sig.type
    raise if f.rest_keywords || !f.trailing_positionals.empty? || !sig.type_params.empty?
    kinds = []
    f.required_positionals.each { decoded << _1.type.to_s; kinds << "req" }
    f.optional_positionals.each { decoded << _1.type.to_s; kinds << "opt" }
    if f.rest_positionals
      decoded << f.rest_positionals.type.to_s
      kinds << "rest"
    end
    if f.has_keyword? || r[:signature].any? { |kind,_| %w[keyreq key].include?(kind) }
      keys = f.required_keywords.merge(f.optional_keywords)
      source = []
      r[:signature].each_with_index do |(kind,name),i|
        next unless %w[keyreq key].include?(kind)
        source << {name:name,optional:kind=="key",ty:ledger.fetch(r[:slots][i][:index]).last}
        decoded << keys.fetch(name.to_sym).type.to_s
        kinds << kind
      end
      actual = [f.required_keywords,f.optional_keywords].each_with_index.flat_map do |kw,j|
        kw.map { |name,param| {name:name.to_s,optional:j==1,ty:param.type.to_s} }
      end
      named << {source:source,decoded:actual}
    end
    implicit = {
      ["::StoriesController","instance","track_story_reads"] => "{ () -> void }",
      ["::CabinetHelper","instance","as_user"] => "{ () -> void }",
      ["::CommentVoteHydrator","instance","each"] => "{ (::Comment?) -> void }",
      ["::CommentVoteHydrator::StoryThreadWindow","instance","each"] => "{ (::Comment?) -> void }",
      ["::CommentVoteHydrator","instance","each_thread"] => "{ (::Story, ::CommentVoteHydrator::StoryThreadWindow) -> void }"
    }[k]
    if k==["::StoryText","singleton","cached?"]
      raise "optional yield mismatch" unless sig.block && !sig.block.required &&
        sig.block.location.source=="?{ (::String) -> void }" && r[:node].slice.include?("yield body if block_given?")
    elsif implicit
      raise "implicit yield mismatch" unless r[:node].slice.include?("yield") && sig.block&.required &&
        sig.block.location.source == implicit
    elsif sig.block
      raise unless sig.block.required
      b = sig.block.type
      if r[:signature].last&.first == "block"
        decoded << "{ (#{b.param_to_s}) -> #{b.return_type} }"
        kinds << "block"
      else
        raise unless k == ["::Stats","singleton","cache_monthly_graph"] &&
          sig.block.location.source == "{ () -> ::Array[::String | ::Integer] }" && r[:body].include?("yield")
      end
    end
    raise k.inspect unless kinds == r[:signature].map(&:first)
    if init
      raise unless f.return_type.to_s == "void" && m.visibility == :private
      decoded << nil
    else
      decoded << f.return_type.to_s
    end
  end
  slots = r[:slots].map.with_index do |s,i|
    {id:s[:id],derived:ledger.fetch(s[:index]).last,decoded:decoded[i]}
  end
  {key:JSON.generate(k),slots:slots,declared:!!m,initializer:init}
end
raise unless members.empty?
unless named.empty?
  kw = "#{out}/named.json"
  File.write(kw,JSON.generate(named))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/Named.lean",kw)
  raise log unless ok.success?
  File.write("#{out}/named.log",log)
end
input = "#{out}/whole.json"
File.write(input,JSON.generate(groups))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/WholeLedger.lean",input)
File.write("#{out}/whole.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == groups.select { _1[:declared] }.map { _1[:key] }
p methods:groups.count { _1[:declared] },decoded:groups.sum { _1[:slots].count { |s| s[:decoded] } }
