load File.join(__dir__,"query91.rb")
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
facts = []
Dir["tmp/pre-where93/*.rbs"].sort.each do |src|
  text = File.read(src)
  pin = Digest::SHA256.hexdigest(text)
  text.gsub!(/^  def (where|not|self\.where): .*$(?:\n +\| .*?$)*/) do |group|
    name = $1
    result = group[/\(::String sql, \*untyped binds\) -> (::\w+::ActiveRecord_Relation)$/,1]
    next group unless result
    deps = ["standard_relation","where_exists",name]
    ok = !held.intersect?(deps)
    facts << {src:,pin:,name:,result:,deps:,ok:}
    ok ? group+"\n           | (::Arel::Nodes::Exists) -> #{result}" : group
  end
  File.write("#{root}/sig/sigfactory/#{File.basename(src)}",text)
end
File.write("#{root}/where93-proof.json",JSON.pretty_generate(facts))
