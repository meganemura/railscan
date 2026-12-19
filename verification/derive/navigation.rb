# frozen_string_literal: true
require_relative "inventory"
require "open3"

root,chain,out = ARGV
Dir.mkdir(out)
files = %w[pages graphs actions pairs keys].map { File.realpath("#{chain}/#{_1}/#{_1}.json") }
prior = JSON.parse(File.read(files.first)).fetch("arms").first.fetch("actual")
base = File.read("#{chain}/pages/arm0.rbs")
rows = Inventory.sources(root)
def slots_for(r)
  (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
end
raise unless rows.flat_map { slots_for(_1) } == prior.map(&:first)
def entry(rows,owner,name,digest=nil)
  found = rows.select { _1[:key] == [owner,:instance,name] }
  raise name.to_s unless found.one?
  r = found.first
  raise unless !digest || Digest::SHA256.hexdigest(r[:node].slice) == digest
  r
end
search = "::Search"
helper = "::ApplicationHelper"
per = entry(rows,search,:per_page)
cap = entry(rows,search,:max_matches)
raise unless per[:body] == "20" && cap[:body] == "per_page * 20"
pages = entry(rows,search,:page_count,"17f8b41c3eeee65e9389baaa13d2dac5fe0546d7ffbf0672e05c0bb7eb901fbe")
count = entry(rows,helper,:page_count,"e203f7bf7d7c2154a9e6220e8277213ba71a1fee54aba434b10a57fc6c250786")
links = entry(rows,helper,:page_numbers_for_pagination,"ccaa9e375c06c3d38b4a8a37ac1a3fbb0788119b45483c6fc6704dfeed0b1f1e")
facts = {
  links[:path]=>["MAX_PAGES = 15"],
  per[:path]=>["attr_reader :q, :what, :order, :page, :searcher","@page = params[:page].to_i"],
  "app/controllers/moderations_controller.rb"=>["ENTRIES_PER_PAGE = 50","helpers.page_count(@moderations.count, ENTRIES_PER_PAGE)"],
  "app/views/search/index.html.erb"=>["page_numbers_for_pagination(@search.page_count, @search.page)"]
}.map do |path,patterns|
  source = File.read("#{root}/#{path}")
  [path,Digest::SHA256.hexdigest(source),patterns.map { |s| source.index(s) or raise s }]
end
writes = []
links[:node].body.breadth_first_search do |n|
  if Prism::CallNode === n && n.receiver&.slice == "pages" && ![:last,:[]].include?(n.name)
    op = case n.name
    when :push then "push"
    when :unshift then "prepend"
    when :shift,:pop then n.name.to_s
    else raise n.slice
    end
    if n.arguments
      op += case n.arguments.slice
      when '"..."' then "Text"
      when "pages.last + 1","pages[0] - 1","1","max" then "Int"
      else raise n.slice
      end
    end
    writes << [n.location.start_offset,op]
  end
  false
end
plan = {per:slots_for(per).first,cap:slots_for(cap).first,pages:slots_for(pages).first,
  count:slots_for(count),links:slots_for(links),edits:writes.sort.map(&:last),writes:writes,facts:facts}
deps = %w[integer conversion pageReader range mutation]
arms = [nil,*deps].map.with_index do |drop,i|
  text = +""
  unless drop == "integer"
    text << "class ::Search\n  def max_matches: () -> ::Integer\n"
    text << "  def page_count: () -> ::Integer\n" unless drop == "conversion"
    text << "end\nmodule ::ApplicationHelper\n  def page_count: (::Integer, ::Integer) -> ::Integer\n"
    text << "  def page_numbers_for_pagination: (::Integer, ::Integer) -> ::Array[::Integer | ::String]\n" unless drop
    text << "end\n"
  end
  File.write("#{out}/arm#{i}.rbs",base+text)
  add = {}
  RBS::Parser.parse_signature(text).last.each do |d|
    d.members.each do |m|
      r = entry(rows,d.name.to_s,m.name)
      raise unless m.kind == :instance && !m.visibility && m.overloads.one?
      mt = m.overloads.first.method_type
      raise unless !mt.block && mt.type_params.empty? && ["","::Integer, ::Integer"].include?(mt.type.param_to_s)
      types = mt.type.required_positionals.map { _1.type.to_s } + [mt.type.return_type.to_s]
      raise unless types.size == slots_for(r).size
      slots_for(r).zip(types).each { |id,t| raise if add.key?(id); add[id] = t }
    end
  end
  actual = prior.map { |id,t| [id,t || add.delete(id)] }
  raise unless add.empty?
  p [drop,actual.count(&:last)]
  {available:deps-[drop],actual:actual}
end
bad = arms.first[:actual].map(&:dup)
bad.assoc(plan[:links].last)[1] = "::Array[::Integer]"
arms << arms.first.merge(actual:bad)
arms << arms.first.merge(available:deps-["conversion"])
path = "#{out}/nav.json"
File.write(path,JSON.generate({plan:plan,arms:arms}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"nav",*files)
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*6+[false]*3
puts log.lines.last
