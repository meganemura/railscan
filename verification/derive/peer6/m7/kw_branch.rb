require_relative "forward_catalog"
base,ledger,out = ARGV
split = ARGV[4] == "split"
rows = JSON.parse(pin(ledger,"28d1337165939042a9c44ff99961cfd75c22a45304ab6fdd988f08c3be35bc5f")).first
names = %w[house_toolbar_button house_toolbar_file_upload_button book_part_create_button leaf_item_tag leaf_nav_tag]
calls = rows.select { |r| names.include?(r[2]) }
raise unless calls.size == 14 && calls.map { |r| r[2] }.uniq.sort == names.sort
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
expected = {}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |file|
  src = File.read(file)
  deltas = []
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      name = m.name.to_s
      next unless names.include?(name)
      raise unless m.overloads.one? && m.kind == :instance
      typ = m.overloads.first.method_type
      fn = typ.type
      raise unless fn.rest_keywords.type.to_s == "untyped" && fn.required_keywords.empty?
      raw = typ.location.source
      narrow = raw.sub(/, \*\*untyped(?: options)?\)/,")")
      raise raw if raw == narrow
      key = [decl.name.to_s,name]
      raise if expected.key?(key)
      expected[key] = [RBS::Parser.parse_method_type(narrow).to_s,typ.to_s]
      replacement = narrow+"\n    | "+raw
      if split
        replacement = fn.optional_keywords.empty? ? "[K] "+raw.sub("**untyped","**K") : raw
      end
      deltas << [typ.location.start_pos,typ.location.end_pos,replacement]
    end
  end
  deltas.reverse_each { |a,b,t| src[a...b] = t }
  File.write(file,src) unless deltas.empty?
end
raise unless expected.size == 77
def effective(root,names)
  b,classes = builder(root)
  keys = b.env.interface_decls.keys.select { |k| k.to_s.end_with?("::_View") }
  all = {}
  origins = {}
  (keys + %w[::BooksHelper ::LeavesHelper ::ActionText::TagHelper].map { |s| classes.fetch(s) }).each do |key|
    defn = keys.include?(key) ? b.build_interface(key) : b.build_instance(key)
    defn.methods.each do |name,m|
      next unless keys.include?(key) || names.include?(name.to_s)
      origins[[key.to_s,name.to_s]] = [m.defined_in.to_s,name.to_s]
      all[[key.to_s,name.to_s]] = m.method_types.map(&:to_s)
    end
  end
  [all,origins]
end
before,origins = effective(base,names)
after,new_origins = effective(out,names)
raise unless origins == new_origins
origins.each do |key,origin|
  next if expected.key?(key) || !expected.key?(origin)
  expected[key] = expected.fetch(origin)
end
raise unless before.keys.sort == after.keys.sort
def project(pair,split)
  return pair unless split
  old = pair.last
  t = RBS::Parser.parse_method_type(old)
  return [old] unless t.type.optional_keywords.empty?
  raise unless t.type_params.empty? && t.type.required_keywords.empty?
  ["[K] "+old.sub("**untyped","**K")]
end
expected.each do |key,(narrow,old)|
  raise [key,old,before[key]].inspect unless before.fetch(key) == [old]
  before[key] = project([narrow,old],split)
end
raise (before.to_a - after.to_a).first(2).inspect unless before == after
data = expected.map do |(owner,name),branches|
  {owner:,name:,calls:calls.select { |r| r[2] == name }.map { |r| r[4].map(&:first) },prior:branches.last,decoded:after.fetch([owner,name])}
end
File.write("#{out}/kw.json",JSON.generate(data))
p [before.size,expected.size,calls.size]
raise unless expected.size == 84
a,b = JSON.parse(pin("#{base}/certificate.json","fad055185d94de0249c3fe18a221c7544e4aea6b71418c5dd0489bce6b12f13a"))
raise unless a == b
changed = 0
proposal = a.map do |entry|
  path,owner,side,name = JSON.parse(entry.fetch("key"))
  next entry unless names.include?(name)
  pair = expected.fetch([owner,name])
  raise unless side == "false" && entry.fetch("branches") == pair.last(1)
  changed += 1
  entry.merge("branches"=>project(pair,split))
end
raise unless changed == 5
read = b.map do |entry|
  path,owner,side,name = JSON.parse(entry.fetch("key"))
  next entry unless names.include?(name)
  entry.merge("branches"=>after.fetch([owner,name]))
end
raise unless proposal == read
File.write("#{out}/certificate.json",JSON.generate([proposal,read]))
File.write("#{out}/sig/_external_names.rbs",pin(ARGV.fetch(3),"056aadf4722f69d6d42a4dfc9dbef5e2aa767d3c2f56baece0689cf6e7213789"))
