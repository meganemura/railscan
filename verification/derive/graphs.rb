# frozen_string_literal: true
require_relative "inventory"
require "open3"

root,chain,out = ARGV
Dir.mkdir(out)
files = %w[actions pairs keys].map { File.realpath("#{chain}/#{_1}/#{_1}.json") }
prior = JSON.parse(File.read(files.first)).fetch("arms").first
rows = Inventory.sources(root)
def slots(r)
  (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
end
ids = rows.flat_map { slots(_1) }
raise unless ids == prior.fetch("actual").map(&:first)
stats = rows.select { _1[:key].first == "::Stats" }
raise unless stats.all? { _1[:key][1] == :singleton && _1[:path] == "app/models/stats.rb" } &&
  stats.map { _1[:key].last }.uniq.size == stats.size
methods = stats.to_h { [_1[:key].last,_1] }
{cache_key:"1087e61ccdf00354e08f5f8c5f8e9141c04e59fd732cdba6d8a95de15348b838",
 get_cached_graph:"a68f7791d46bf619531fabe1d0cf2e09055d20d6c19fc392098d75157c5b337a",
 cache_monthly_graph:"8b4da5cc0eb57672863c0200720a40ab91e7e3f4fd9f9c90047c9756afe225be"}.each do |name,sha|
  raise name.to_s unless Digest::SHA256.hexdigest(methods.fetch(name)[:node].slice) == sha
end
writers = stats.filter_map do |r|
  next unless r[:params].empty?
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  send = body.body.first
  next unless Prism::CallNode === send && !send.receiver && send.name == :cache_monthly_graph
  args = send.arguments.arguments
  raise unless args.size == 2 && Prism::SymbolNode === args.first && Prism::HashNode === args.last &&
    Prism::BlockNode === send.block && !send.breadth_first_search { |n|
      Prism::BreakNode === n || Prism::ReturnNode === n || Prism::RescueNode === n }
  fields = args.last.elements
  raise unless fields.size.between?(2,3) && fields.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key } &&
    fields.map { _1.key.unescaped } == %w[graph_title scale_y_divisions extrapolate].take(fields.size)
  options = fields.map do |field|
    case field.value
    when Prism::StringNode then "string"
    when Prism::IntegerNode then "integer"
    when Prism::TrueNode, Prism::FalseNode then "boolean"
    else raise "unknown option"
    end
  end
  digest = Digest::SHA256.hexdigest(send.block.slice)
  shape = case digest
  when "2cd989ba929a7e0bfa4c44a7474b6db74fb2ca3986f92c92db8c7c4b996b359d" then "groupCount"
  when "75c2be9d01a6c62a73c50e2632a89d64cc22644e6924264494775c7e6ef53a7a",
       "3c39e7c61b1bf1b233992d87c51c2bd090d19b7ace86d301f337597040d2d904",
       "7e62fe2c1cbe4f5274234dd81607dfa48610065e5b7a03f74a971affcf6a7233",
       "d09faf3c2cba88f116d2dba1f091bd4be59060edd12ba87243d2ec50a7bdb23e" then "tally"
  else raise "unsupported block"
  end
  {options:options,shape:shape,digest:digest,symbol:args.first.unescaped,slot:slots(r).first,name:r[:key].last}
end
view = File.read("#{root}/app/views/stats/index.html.erb")
reads = view.lines.grep(/Stats\.get_cached_graph/).map do |line|
  line.strip.match(/\A<%= Stats\.get_cached_graph\(:(\w+)\) %>\z/)[1]
end
raise if reads.empty? || reads != writers.map { _1[:symbol] } || reads.uniq != reads
keyArg,keyRet = slots(methods.fetch(:cache_key))
readArg,readRet = slots(methods.fetch(:get_cached_graph))
domain = reads.map { ":#{_1}" }.join(" | ")
deps = %w[dispatch stringCache html_safe write blockReturns monthCounts]
helperName,helperOptions,helperRet = slots(methods.fetch(:cache_monthly_graph))
record = "{ graph_title: ::String, scale_y_divisions: ::Integer, ?extrapolate: bool }"
blockType = "::Array[::String | ::Integer]"
base = File.read("#{chain}/actions/arm0.rbs")
rollback = File.read("#{chain}/actions/no_schema.rbs")
arms = [nil,*deps,"globalSchema","schemaOnly"].map.with_index do |drop,i|
  text = %w[globalSchema schemaOnly].include?(drop) ? rollback.dup : base.dup
  unless drop == "dispatch"
    text << "class ::Stats\n  def self.cache_key: (#{domain}) -> ::String\n"
    unless %w[stringCache html_safe].include?(drop)
      text << "  def self.get_cached_graph: (#{domain}) -> ::ActiveSupport::SafeBuffer\n"
    end
    unless %w[write blockReturns globalSchema].include?(drop)
      unless drop == "monthCounts"
        text << "  def self.cache_monthly_graph: (#{domain}, #{record}) { () -> #{blockType} } -> bool?\n"
      end
      writers.each { text << "  def self.#{_1[:name]}: () -> bool?\n" }
    end
    text << "end\n"
  end
  File.write("#{out}/arm#{i}.rbs",text)
  index = {}
  RBS::Parser.parse_signature(text).last.each do |d|
    d.members.each do |m|
      k = [d.name.to_s,m.kind.to_s,m.name.to_s]
      raise if index.key?(k) || !m.overloads.one? || m.overloading?
      mt = m.overloads.first.method_type
      if k == ["::Stats","singleton","cache_monthly_graph"]
        raise unless mt.block&.required && mt.block.type.param_to_s.empty? &&
          mt.block.type.return_type.to_s == blockType && mt.type.param_to_s == "#{domain}, #{record}" &&
          mt.type_params.empty?
      else
        raise unless !mt.block && mt.type_params.empty? &&
        ["","::String","::Integer, ::Integer","::Story, ::User",domain].include?(mt.type.param_to_s)
      end
      index[k] = mt.type.required_positionals.map { _1.type.to_s } + [mt.type.return_type.to_s]
    end
  end
  actual = ids.map do |id|
    k,_,_,_,slot = JSON.parse(id)
    [id,index[k]&.fetch(slot)]
  end
  raise unless actual.count(&:last) == index.values.sum(&:size)
  p [drop,actual.count(&:last),index.size]
  {available:deps-(drop == "globalSchema" ? ["monthCounts","blockReturns"] : [drop]),actual:actual}
end
schemaOnly = arms.pop
withdrawn = arms.pop
[[keyArg,":users"],[readRet,"::String"],[writers.first[:slot],"bool"]].each do |id,type|
  bad = arms.first[:actual].map(&:dup)
  bad.assoc(id)[1] = type
  arms << arms.first.merge(actual:bad)
end
path = "#{out}/graphs.json"
File.write(path,JSON.generate({schemaOnly:schemaOnly,withdrawn:withdrawn,helperName:helperName,helperOptions:helperOptions,helperRet:helperRet,blockType:blockType,writers:writers,reads:reads,keyArg:keyArg,keyRet:keyRet,
  readArg:readArg,readRet:readRet,viewSha:Digest::SHA256.hexdigest(view),arms:arms}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"graphs",*files)
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*7+[false]*6+[true,false,true]
puts log.lines.last
