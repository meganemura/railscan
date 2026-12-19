# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
require "open3"

root,source,dest,*lost = ARGV
idx = Inventory.index(source)
models = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("models")
edits = []
def reader(idx,owner,name)
  entries = idx[[owner,:instance,name.to_sym]]
  return unless entries.one?
  m = entries.first.last
  return unless m.overloads.one?
  m.overloads.first.method_type.type.return_type.to_s
end
Dir.glob("test/support/**/*.rb",base:root).each do |path|
  src = File.read("#{root}/#{path}")
  tree = Prism.parse(src)
  raise path unless tree.success?
  rows = []
  Inventory.walk(tree.value,"",rows)
  rows.each do |r|
    next unless r[:params].one? && r[:body] && !r[:node].receiver
    match = /\A(\w+) = \1\.(\w+)\.(\w+) \|\| \1\s+\1\.(\w+)\.pluck\(:(\w+)\)\z/.match(r[:body])
    next unless match && match[1] == r[:params].first
    _,first,back,many,column = match.captures
    choices = models.filter_map do |m|
      owner = "::#{m["name"]}"
      mid = reader(idx,owner,first)&.delete_suffix("?")
      next unless mid && reader(idx,mid,back) == "#{owner}?"
      proxy = reader(idx,owner,many)
      next unless proxy&.end_with?("::ActiveRecord_Associations_CollectionProxy")
      pluck = idx[[proxy,:instance,:pluck]]
      next unless pluck.one?
      ts = pluck.first.last.overloads.filter_map do |o|
        f = o.method_type.type
        f.return_type.to_s if f.required_positionals.one? &&
          f.required_positionals.first.type.to_s.split(" | ").include?(":#{column}")
      end.uniq
      next unless ts.one? && ts.first.start_with?("::Array[") && Inventory.concrete?(ts.first)
      [owner,mid,proxy,ts.first]
    end
    next unless choices.one?
    owner,mid,proxy,result = choices.first
    kind = "::_Required" + Digest::SHA256.hexdigest([owner,first,mid].to_json)[0,12]
    entries = idx[r[:key]]
    next unless entries.one?
    file,method = entries.first
    next unless method.overloads.one?
    f = method.overloads.first.method_type.type
    next unless f.required_positionals.one? && f.required_positionals.first.type.to_s == "untyped" &&
      f.return_type.to_s == "untyped"
    param = "(#{owner} & #{kind})"
    dependencies = [[owner,first],[mid,back],[owner,many],[proxy,"pluck",column]]
    needs = dependencies.map { _1.join("#") } + ["entry/#{owner}/#{first}","schema/#{column}"]
    edge = {owner:owner,first:reader(idx,owner,first),parent:mid,back:reader(idx,mid,back),
      collection:proxy,result:result,needs:needs}
    edits << {edge:edge,file:file,site:r[:site],path:path,source:Digest::SHA256.hexdigest(src),old:method.location.source,
      new:method.location.source.sub("untyped",param).sub(/untyped\z/,result),
      declaration:"interface #{kind}\n  def #{first}: () -> #{mid}\nend",
      dependencies:dependencies,
      requires:["non-null first association at entry","ordinary AR model truthiness","stable dispatch and schema",
        "supported inputs restricted to unique boot candidate","no receiver mutation during expression"],
      confirmed:false}
  end
end
Dir.mkdir(dest)
input = "#{dest}/edges.json"
File.write(input,JSON.pretty_generate(edits.map { _1.fetch(:edge) }))
out,ok = Open3.capture2e("lean","--run",File.join(__dir__,"Rebind.lean"),input,*lost)
raise out unless ok.success?
accepted = JSON.parse(out.lines.last)
raise unless accepted.size == edits.size
File.write("#{dest}/replay.json",JSON.pretty_generate({lost:lost,results:accepted,
  facts:Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest,
  declarations:Dir["#{source}/**/*.rbs"].sort.to_h { |f| [f.delete_prefix(source+"/"),Digest::SHA256.file(f).hexdigest] }}))
edits = edits.zip(accepted).filter_map do |e,t|
  next unless t
  raise unless t == e[:edge][:result]
  e
end
FileUtils.cp_r(source,"#{dest}/sig")
edits.group_by { _1[:file] }.each do |file,group|
  path = "#{dest}/sig/#{file}"
  text = File.read(path)
  group.each do |e|
    raise file unless text.scan(e[:old]).size == 1 && text.sub!(e[:old],e[:new])
  end
  text << "\n" + group.map { _1[:declaration] }.uniq.join("\n") + "\n"
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write("#{dest}/plans.json",JSON.pretty_generate(edits))
puts edits.size
