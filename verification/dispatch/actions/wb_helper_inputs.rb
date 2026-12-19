require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,peer,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
digest=Digest::SHA256.file(peer).hexdigest
raise unless digest=="64d41f43b372d673faa41da5800e3b1b43c68c63afa12097a6d833971160d2d1"
decls=RBS::Parser.parse_signature(File.read(peer)).last
pins={"pages"=>"9fff6cfb199f740dd5d63eb7bf5d6eadadf2e2e7885a3beb9da4cf71ea8726a4",
 "searches"=>"78575b595015422656676533350bd3ea91badb8d854743381fb9a1d194331a4d"}
contracts={
 "word_count"=>["markdown content","blank guard else pluralize"],
 "page_title"=>["leaf and book present","Array#to_sentence"],
 "sanitize_content"=>["rendered HTML or nil","Rails sanitize"],
 "sanitize_search_result"=>["FTS string or nil","Rails sanitize"],
 "search_result_text"=>["FTS string or nil","existing CGI exit"],
 "whole_word_matchers"=>["leaf and book present","matches_for_highlight Array[String]","fresh Regexp map"]
}
raise unless File.read(base+"/leaf.rbs").include?("def matches_for_highlight: (untyped terms) ?{ (?) -> untyped } -> ::Array[::String]")
require_relative "wb_view_sites"
sites,explicit,unknown=ViewSites.scan(root,contracts.keys)
expected={"sanitize_content" => "f5eef39581fa3c868d253069112e992148222f85d0eb81226e7311727dddcc48", "whole_word_matchers" => "027f83da95ac61cbb5e64e02426f2e7b52f0995a9cf1689a18b135525d03f8da", "sanitize_search_result" => "5fc00da33f7c6939cf22bcea6d518ec3b7ab869cc43667981046e2a65de84074", "page_title" => "16db787aa0004d6820d1aad0f9856ebfc3c282e6a266c9e81dffe6e9eb7d9eea", "word_count" => "1debd39648905749c47d4ec17f0cb0581035dd694e9ae21ed7fd80474366af29", "search_result_text" => "ba225d9e756773585371d678eef70ce655db9055dc8f7db7c809520e04996846"}
held=contracts.keys.select { |name| expected[name]!=Digest::SHA256.hexdigest(JSON.generate(sites[name])) || unknown.any? { _1.last.include?(name) } }
%w[page leaf/searchable].each do |stem|
  path="app/models/#{stem}.rb"
  next if files.fetch(path)==Digest::SHA256.file(root+"/"+path).hexdigest
  held.concat(stem=="page" ? %w[sanitize_content word_count] : %w[search_result_text sanitize_search_result whole_word_matchers])
end
changes={}
FileUtils.cp_r(base,out)
pins.each do |stem,sha|
  path="app/helpers/#{stem}_helper.rb"
  raise unless files[path]==sha && Digest::SHA256.file(root+"/"+path).hexdigest==sha
  dest=out+"/#{stem}_helper.rbs"
  src=File.read(dest)
  owner="::#{stem.capitalize}Helper"
  methods=RBS::Parser.parse_signature(src).last.find { _1.name.to_s==owner }.members.grep(RBS::AST::Members::MethodDefinition)
  edits=[]
  decls.select { _1.name.to_s==owner }.flat_map(&:members).each do |candidate|
    name=candidate.name.to_s
    next if held.include?(name)
    deps=contracts.fetch(name)
    next if deps.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(name)
    local=methods.select { _1.name==candidate.name && _1.kind==:instance }
    raise unless local.one? && local.first.overloads.one? && candidate.overloads.one?
    a,b=[local.first,candidate].map { _1.overloads.first.method_type.type }
    raise unless a.required_positionals.size==b.required_positionals.size
    pairs=[[a.return_type,b.return_type]]
    unless ENV["OPEN"]=="1" || ENV["OPEN"].to_s.split(",").include?(name) || unknown.any? { _1.last.include?(name) }
      pairs+=a.required_positionals.zip(b.required_positionals).map { |x,y| [x.type,y.type] }
    end
    pairs.each do |x,y|
      next if x.to_s==y.to_s
      raise name unless x.to_s=="untyped"
      edits << [x.location.start_pos,x.location.end_pos,y.to_s]
      (changes[name]||=[]) << [x.location.start_line,y.to_s,deps]
    end
  end
  edits.sort.reverse_each { |a,b,type| src[a...b]=type }
  RBS::Parser.parse_signature(src)
  File.write(dest,src)
end
File.write(out+".json",JSON.pretty_generate({boot:,digest:,pins:,sites:,explicit:,unknown:,held:,expected:,changes:,verified:false,rename:false,
 assumes:["ordinary Rails helpers","template and helper entries closed for inputs; textual sites are inventory only",
 "standard values on normal return; no subclass overrides","private matcher receives unmodified array"],
 holds:["BooksHelper checker exception","templates not checked by Ruby source checker"]}))
p changes.transform_values(&:size)
