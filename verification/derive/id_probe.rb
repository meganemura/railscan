# frozen_string_literal: true
require_relative "inventory"
require "fileutils"

# Specialize from a stable field, a generated singleton [] signature,
# and all registered constructors. Never treat the upper bound as the
# receiver identity. The exact arm is a negative control.
root,source,fields,inputs,out = ARGV
rows = Inventory.measure(root,source)
idx = Inventory.index(source)
plans = []
JSON.parse(File.read(fields)).fetch("proof").each do |field|
  m = /\Asingleton\((::\w+(?:::\w+)*)\)\z/.match(field["type"])
  next unless m
  base = m[1]
  owner = field.fetch("owner")
  reader = field.fetch("slot").delete_prefix("@")
  init = rows.find { _1[:key] == [owner,:instance,:initialize] }
  op = rows.find { _1[:key] == [base,:singleton,:[]] }
  next unless init && op && init[:sha] == field["source"] && init[:decl] == field["upstream"]
  next unless init[:body].lines.first.strip == "@#{reader} = #{field["arg"]}" &&
    op[:params].one? && op[:body] == "new(#{op[:params].first})" && op[:types].last == base
  arg = op[:types].first
  next unless arg.match?(/\A::\w+(?:::\w+)*\z/)
  sig = idx[[owner,:instance,reader.to_sym]]
  next unless sig.one?
  file,decl = sig.first
  prior = decl.location.source
  next unless prior == "def #{reader}: () ?{ (?) -> untyped } -> untyped"
  regs = File.readlines(inputs).map { JSON.parse(_1) }.select do |e|
    e["rule"] == "registered.attribute.constructor" && e["sha"] == init[:sha] &&
      e["name_byte"] == init[:node].name_loc.start_offset && !e["verified"]
  end
  next unless regs.one?
  classes = regs.first.fetch("sources").map do |s|
    raise unless "::#{s["adapter"]}" == owner && s["verified"] == false
    "::#{s.fetch("reads")}"
  end.uniq.sort
  next unless classes.any? && classes.all? { |k| Dir["#{source}/**/*.rbs"].any? { |p| File.readlines(p).map(&:strip).include?("class #{k} < #{base}") } }
  name = "::_Factory" + Digest::SHA256.hexdigest([base,arg].to_json)[0,12]
  plans << {owner:owner,file:file,prior:prior,reader:reader,base:base,arg:arg,interface:name,
    registrations:classes,source:init[:sha],factory_source:op[:sha],input:field["type"],
    requires:["closed constructor family including base","all subclasses inherit compatible [] and new",
      "normal constructor produces receiver instance","all field writes preserve registered class object"],
    confirmed:false}
end
raise "no factory" if plans.empty?
Dir.mkdir(out)
File.write("#{out}/plans.json",JSON.pretty_generate(plans))
%w[exact protocol].each do |tag|
  dir = "#{out}/#{tag}"
  FileUtils.cp_r(source,dir)
  plans.each do |p|
    path = "#{dir}/#{p[:file]}"
    text = File.read(path)
    type = tag == "exact" ? p[:input] : "(::Class & #{p[:interface]})"
    raise unless text.sub!(p[:prior],p[:prior].delete_suffix("untyped") + type)
    if tag == "protocol"
      text << "\ninterface #{p[:interface]}\n  def `[]`: (#{p[:arg]}) -> #{p[:base]}\nend\n"
    end
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
