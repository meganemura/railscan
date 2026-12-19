base,both,neither,view_only,page_only=ARGV
files=%w[book/accessable.rbs demo_content.rbs]
files.each_with_index do |file,i|
  read=->(dir){File.readlines(File.join(dir,file))}
  before=read.call(base)
  after=read.call(both)
  raise unless read.call(neither)==before && read.call([page_only,view_only][i])==before
  raise unless read.call([view_only,page_only][i])==after
  changed=after-before
  raise unless changed.one? && changed.first.include?(["::User user","untyped page, ::Hash[::String, ::Page] pages"][i])
  raise unless before.map { _1.split("?{").last }==after.map { _1.split("?{").last }
end
leaf=Struct.new(:slug)
page=Struct.new(:leaf)
[nil,page.new(nil),page.new(leaf.new("key"))].each do |value|
  entries={}
  begin
    entries[value.leaf.slug]=value
  rescue NoMethodError
    raise unless entries.empty?
    next
  end
  raise unless entries=={"key"=>value} && value.is_a?(page)
end
