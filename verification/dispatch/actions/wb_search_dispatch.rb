require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
sites = []
highlight = []
owners = []
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && n.name == :unique_matching_terms
      highlight << [path,n.location.start_line,n.arguments.arguments.map(&:slice),id]
    end
    if Prism::CallNode === n && n.name == :sanitize_for_index
      sites << [path,n.location.start_line,n.arguments.arguments.fetch(0).slice,id]
    elsif Prism::DefNode === n && n.name == :searchable_content
      owners << [path,n.location.start_line,id]
    end
    false
  end
end
raise unless sites.map { _1[1,2] }.sort == [78,84].product(%w[searchable_content title])
raise unless owners.map(&:first).sort == %w[leafable page section].map { "app/models/#{_1}.rb" }
inputs = {}
read = lambda do |stem|
  text = File.read(base+"/"+stem+".rbs")
  inputs[stem] = Digest::SHA256.hexdigest(text)
  text
end
blocked = ENV.fetch("REVOKE","").split
targets = {"page"=>"::String","section"=>"::String?","leafable"=>"::String?"}
FileUtils.cp_r(base,out)
seeds = {}
raise unless highlight.map { _1.take(3) } == [["app/models/leaf/searchable.rb",52,["content"]]]
targets.each do |stem,type|
  rows = read.call(stem).lines.grep(/^  def searchable_content:/)
  if ENV["SEED"] && rows.one? && rows.first.end_with?(" -> untyped\n") && !blocked.include?(stem)
    src = read.call(stem)
    if stem == "section"
      raise unless src.include?("def body: () -> ::String?")
    end
    replacement = rows.first.sub(/ -> untyped$/, " -> "+type)
    src.sub!(rows.first,replacement)
    RBS::Parser.parse_signature(src)
    File.write(out+"/"+stem+".rbs",src)
    seeds[stem] = type
    rows = [replacement]
  end
  blocked << stem unless rows.one? && rows.first.chomp.end_with?(" -> "+type)
end
picture = read.call("picture")
blocked << "leafable" unless picture.include?("include ::Leafable") && !picture.include?("def searchable_content:")
leaf = read.call("leaf")
blocked << "title" unless leaf.lines.grep(/^  (?:%a\{pure\} )?def title:/).map(&:strip).sort ==
  ["%a{pure} def title: () -> ::String?", "def title: () -> ::String"]
blocked << "fts" unless ENV["FTS"]
paths = %w[page section leafable dispatch]
ledger = []
{"leaf"=>[["searchable_content"," -> untyped\n"," -> ::String?\n",paths]],
 "leaf/searchable"=>[
   ["unique_matching_terms","untyped content","::String content",%w[fts closed]],
   ["searchable?"," -> untyped\n"," -> ::String?\n",paths],
   ["sanitize_for_index","untyped text","::String? text",paths+%w[title closed]],
   ["sanitize_for_index"," -> untyped\n"," -> ::String?\n",paths+%w[title closed sanitizer]]
 ]}.each do |stem,plans|
  src = read.call(stem)
  plans.each do |name,from,to,deps|
    missing = deps & blocked
    ledger << [stem,name,from,to,deps,missing]
    next unless missing.empty?
    row = src.lines.select { _1.match?(/^  (private )?def #{Regexp.escape(name)}: /) }
    raise name unless row.one? && row.first.include?(from)
    src.sub!(row.first,row.first.sub(from,to))
  end
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+stem+".rbs",src)
end
effects = [
 ["after_create_commit",78,"insert attempted"],
 ["after_update_commit or reindex",84,"update attempted; zero changes permits insert at 86"],
 ["after_destroy_commit",91,"delete attempted"]
]
File.write(out+".json",JSON.pretty_generate({boot:,inputs:,highlight:,seeds:,owners:,targets:,sites:,ledger:,effects:,verified:false,rename:false,
  assumes:["FTS5 highlight via pick returns String or nil, L52 excludes nil, stable local",
    "normal ERB html_escape returns String, Section body nullable, default nil widened for overrides",
    "only Page Section Picture; stable delegated_type and lookup; Picture inherits Leafable",
    "closed private calls, standard String and nil html_safe?, FullSanitizer normal String or nil",
    "truthy callback filter does not constrain later read; transaction result nil does not prove rollback"]}))
p blocked
