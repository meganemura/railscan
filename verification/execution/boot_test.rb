require_relative "boot_replay"
require "tmpdir"

Dir.mktmpdir do |root|
  path = File.join(root,"app/models")
  FileUtils.mkdir_p(path)
  file = File.join(path,"entry.rb")
  File.write(file,"class Entry; def to_param = label; end")
  base = {"owner"=>"Entry","column"=>"label","not_null"=>true,"default"=>"","new"=>"","assigned"=>nil}
  raise unless replay(root,[base]) == 2
  [[base,base],[base.merge("column"=>"other")],[base.merge("new"=>nil)],
   [base.except("default")],[base.merge("assigned"=>"")]].each do |cases|
    begin
      replay(root,cases)
    rescue RuntimeError => e
      raise unless ["duplicate","reader shape","observation mismatch","incomplete"].include?(e.message)
      next
    end
    abort "accepted mutation"
  end
  classes = base.merge("line"=>1,"classes"=>true,"new"=>"String","assigned"=>"NilClass")
  raise unless replay(root,[classes]) == 2
  [classes.merge("line"=>2),classes.merge("assigned"=>"String"),classes.merge("not_null"=>nil)].each do |bad|
    begin
      replay(root,[bad])
    rescue RuntimeError => e
      raise unless ["line mismatch","class mismatch","incomplete"].include?(e.message)
      next
    end
    abort "accepted table mutation"
  end
  File.write(file,"class Entry; def to_param = label || 1; end")
  begin
    replay(root,[base])
    abort "accepted body substitution"
  rescue RuntimeError => e
    raise unless e.message == "reader shape"
  end
end
puts "9 replay mutations rejected"
