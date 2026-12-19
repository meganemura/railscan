require "prism"
require "digest"
require "json"
app,dir=ARGV
lock=File.read("#{app}/Gemfile.lock")
%w[activerecord activemodel].each{|gem|raise unless lock.include?("    #{gem} (8.1.4.1)")}
schema=File.read("#{app}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema)=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
sites=[]
excluded=[]
inventory="#{dir}/lobsters.json"
raise unless Digest::SHA256.file(inventory).hexdigest=="e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"
JSON.load_file(inventory).each do |path,sha,_|
  file="#{app}/#{path}"
  raise unless Digest::SHA256.file(file).hexdigest==sha
  tree=Prism.parse_file(file)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:attribute
      if n.receiver
        excluded<<[path,n.slice]
        next false
      end
      klass=tree.value.statements.body.grep(Prism::ClassNode).find{|k|k.body.body.include?(n)}
      raise n.slice unless klass && !n.receiver && !n.block
      owner=klass.constant_path.slice
      raise owner unless klass.superclass.slice=="ApplicationRecord"
      name,kind,*tail=n.arguments.arguments
      raise unless [name,kind].all?{|a|Prism::SymbolNode===a}
      raise n.slice unless tail.empty? || tail.map(&:slice)==["default: false"]
      table=schema.split(%(create_table "#{owner=="Story" ? "stories" : owner.downcase+"s"}",)).fetch(1).split(/^  end/).first
      raise if table.include?('"' + name.unescaped + '"')
      sites<<{owner:"::#{owner}",field:name.unescaped,kind:kind.unescaped,
        defaultFalse:!tail.empty?,path:path,sha:sha,line:n.location.start_line,source:n.slice}
    end
    false
  end
end
raise unless sites.size==11 && sites.uniq{|s|s.values_at(:owner,:field)}.size==11
File.write("#{dir}/attributes.json",JSON.pretty_generate(sites))
p sites.map{|s|s[:kind]}.tally
p excluded
File.write("#{dir}/foreign.json",JSON.pretty_generate(excluded))
