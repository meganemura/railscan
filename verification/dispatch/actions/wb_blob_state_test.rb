require_relative "wb_blob_state"
guard=JSON.parse(File.read(ARGV.fetch(0)))
rows=guard.fetch("rows")
raise unless rows.map{|r|r["owner"]}.sort==%w[Book Picture]
b="::ActiveStorage::Blob"
n=b+"?"
x="unreachable_true_arm"
normal=[b,b,b,x,n]
rows.each do |row|
  check=lambda do |key,expected|
    got=BlobState.paths(row,[key]).map{|p|p.fetch(:result)}
    raise [key,got].inspect unless got==expected
  end
  check.call("none",normal)
  check.call("enforced_fk",[n,n,b,x,n])
  check.call("existing_match",[b,n,b,x,n])
  check.call("retained_assignment",[b,b,n,x,n])
  check.call("delete_change",[b,b,b,n,n])
  check.call("Book.clean_target",row["owner"]=="Book" ? [n,n,n,x,n] : normal)
  check.call("Picture.same_attachment",row["owner"]=="Picture" ? [n,n,n,x,n] : normal)
  check.call("standard_proxy",["untyped"]*5)
end
puts "two sites x eight premise sets checked"
