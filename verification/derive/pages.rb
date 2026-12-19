# frozen_string_literal: true
require_relative "inventory"
require "open3"

root,chain,out = ARGV
Dir.mkdir(out)
graphs = File.realpath("#{chain}/graphs/graphs.json")
prior = JSON.parse(File.read(graphs)).fetch("arms").first
base = File.read("#{chain}/graphs/arm0.rbs")
rows = Inventory.sources(root)
def ids_for(row)
  (0..row[:params].size).map { JSON.generate([*row.values_at(:key,:path,:sha,:site),_1]) }
end
ids = rows.flat_map { ids_for(_1) }
raise unless ids == prior.fetch("actual").map(&:first)

def declarations(model)
  names = %w[Scope Limited Offset Presented Hydrated].map { "_#{model}Page#{_1}" }
  methods = %w[limit offset for_presentation hydrate to_a]
  user = "::User?"
  args = ["::Integer","::Integer",model == "Topic" ? user : "",user,""]
  names.each_with_index.to_h do |name,i|
    result = names[i+1] ? "::#{names[i+1]}" : "::Array[::#{model}]"
    [name,[methods[i],"(#{args[i]}) -> #{result}"]]
  end
end

plans = [
  ["Story","::StoriesController",6,"cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"],
  ["Topic","::TopicsController",8,"606d9130a1b69fc4c84a714c3f2b33241899c8a9efe2c9615a85a18bd1cc50ef"]
].map do |model,owner,count,sha|
  group = rows.select { _1[:key].first == owner }
  raise unless group.map { _1[:sha] }.uniq == [sha]
  lookup = lambda do |name|
    found = group.select { _1[:key] == [owner,:instance,name] }
    raise unless found.one?
    ids_for(found.first)
  end
  arg,ret = lookup.call(:paginate)
  opts,block,cache = lookup.call(:get_from_cache)
  entries,blocks,sites = [],[],[]
  group.each do |r|
    r[:node].body&.breadth_first_search do |n|
      if Prism::CallNode === n && n.name == :paginate
        raise if n.receiver || n.block || !n.arguments.arguments.one?
        entries << n.location.start_offset.to_s
        sites << [r[:key],n.location.start_line,n.arguments.slice]
      elsif Prism::CallNode === n && n.name == :get_from_cache
        raise if n.receiver || !n.block.parameters.nil? || !n.block.body.body.one?
        inner = n.block.body.body.first
        raise unless Prism::CallNode === inner && inner.name == :paginate
        blocks << inner.location.start_offset.to_s
      end
      false
    end
  end
  raise unless entries.size == count && blocks.size == (model == "Topic" ? 8 : 5) && (blocks-entries).empty?
  # Census the entire file separately, including class bodies and nested blocks.
  census,wrapped = [],[]
  Prism.parse_file("#{root}/#{group.first[:path]}").value.breadth_first_search do |n|
    if Prism::CallNode === n
      census << n.location.start_offset.to_s if n.name == :paginate
      if n.name == :get_from_cache
        wrapped << n.block.body.body.first.location.start_offset.to_s
      end
    end
    false
  end
  raise unless entries.sort == census.sort && blocks.sort == wrapped.sort
  {inventory:census.sort,cachedEntries:wrapped.sort,model:model,owner:owner,arg:arg,ret:ret,opts:opts,blockSlot:block,cached:cache,
    entries:entries.sort,blocks:blocks.sort,sites:sites}
end

deps = %w[closed scope array options forward hit]
arms = [nil,*deps].map.with_index do |drop,i|
  text = base.dup
  protocols = {}
  unless %w[closed scope array].include?(drop)
    plans.each do |p|
      model = p[:model]
      declarations(model).each do |name,(meth,sig)|
        protocols[name] = [meth,sig]
        text << "interface #{name}\n  def #{meth}: #{sig}\nend\n"
      end
      tuple = "[::Array[::#{model}], bool]"
      text << "class #{p[:owner]}\n  private def paginate: (::_#{model}PageScope) -> #{tuple}\n"
      unless drop
        value = model == "Story" ? "::User" :
          "{ param: ::String, dur: ::Integer, intv: ::String, human: ::String, placeholder: false }"
        text << "  private def get_from_cache: (?::Hash[::Symbol, bool | ::String | #{value}]) " \
          "{ (?::String, ?::ActiveSupport::Cache::WriteOptions) -> #{tuple} } -> #{tuple}\n"
      end
      text << "end\n"
    end
  end
  File.write("#{out}/arm#{i}.rbs",text)
  # Preserve the entire prior file byte-for-byte. Reparse the new declarations.
  raise unless text.start_with?(base)
  extra = {}
  RBS::Parser.parse_signature(text.delete_prefix(base)).last.each do |d|
    if RBS::AST::Declarations::Interface === d
      m = d.members.first
      raise unless d.members.one? && m.overloads.one? &&
        protocols.delete(d.name.to_s) == [m.name.to_s,m.overloads.first.method_type.to_s]
      next
    end
    raise unless RBS::AST::Declarations::Class === d
    p = plans.find { _1[:owner] == d.name.to_s }
    d.members.each do |m|
      raise unless m.visibility == :private && m.kind == :instance && m.overloads.one? && !m.overloading?
      mt = m.overloads.first.method_type
      t = mt.type
      raise unless mt.type_params.empty?
      case m.name
      when :paginate
        raise unless !mt.block && t.required_positionals.one? && !extra.key?(p[:arg])
        extra[p[:arg]] = t.param_to_s
        extra[p[:ret]] = t.return_type.to_s
      when :get_from_cache
        raise unless mt.block&.required && t.optional_positionals.one? && !extra.key?(p[:opts])
        opt = t.optional_positionals.first.type.to_s
        raise unless t.param_to_s == "?#{opt}"
        extra[p[:opts]] = opt
        extra[p[:blockSlot]] = "{ (#{mt.block.type.param_to_s}) -> #{mt.block.type.return_type} }"
        extra[p[:cached]] = t.return_type.to_s
      else raise
      end
    end
  end
  raise unless protocols.empty?
  actual = prior["actual"].map { |id,t| [id,t || extra.delete(id)] }
  raise unless extra.empty?
  p [drop,actual.count(&:last)]
  {available:deps-[drop],actual:actual}
end
arms << arms.first.merge(available:deps-["hit"])
arms << arms.first.merge(available:deps-["scope"])
bad = arms.first[:actual].map(&:dup)
bad.assoc(plans.first[:blockSlot])[1] = "{ () -> bool }"
arms << arms.first.merge(actual:bad)
path = "#{out}/pages.json"
File.write(path,JSON.generate({plans:plans,arms:arms}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"pages",graphs,
  *%w[actions pairs keys].map { File.realpath("#{chain}/#{_1}/#{_1}.json") })
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*7+[false]*5
puts log.lines.last
