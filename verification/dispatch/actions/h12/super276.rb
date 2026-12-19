require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
schema=File.read("tmp/ix136/db/schema.rb")
schema_sha=Digest::SHA256.hexdigest(schema)
raise unless schema_sha=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
held=ENV.fetch("HOLD","").split(",")
rows=[]
sources.each do |path,src|
  next unless path.start_with?("app/models/") && src.include?("super&.html_safe")
  file=File.basename(path,".rb")
  tab=schema.split(/^  create_table /).find{|chunk|chunk.start_with?("\"#{file.sub(/y$/, "ie")}s\",")}
  raise unless tab
  cls=Prism.parse(src).value.statements.body.grep(Prism::ClassNode).first
  owner=cls.constant_path.slice
  rbs=File.read("tmp/pre276-#{file}.rbs")
  cls.body.body.grep(Prism::DefNode).each do |d|
    next if d.receiver || d.parameters || d.body&.slice!="super&.html_safe"
    name=d.name.to_s
    column=tab.lines.grep(/^    t\.text "#{name}"/)
    raise unless column.one?
    needs=%W[generated_reader string_cast no_override:#{owner} schema:#{owner} stable_lookup]
    read=!needs.intersect?(held)
    signature=read && !held.include?("html_safe")
    if read
      mod="Dispatch#{owner}Readers"
      rbs.sub!("class ::#{owner} < ::ApplicationRecord\n","class ::#{owner} < ::ApplicationRecord\n  include ::#{mod}\n") or raise
      rbs<<"\nmodule ::#{mod}\n  def #{name}: () -> ::String?\nend\n"
    end
    old="def #{name}: () ?{ (?) -> untyped } -> untyped"
    raise unless rbs.scan(old).one?
    rbs.sub!(old,old.sub(/untyped$/,"::String?")) if signature
    rows<<{path:,owner:,name:,line:d.location.start_line,column:column.first,needs:,read:,signature:,normal:["nil","String"],verified:false}
  end
  File.write("#{root}/sig/sigfactory/#{file}.rbs",rbs)
end
raise unless rows.size==3
File.write("#{root}/super276-proof.json",JSON.pretty_generate({pins:,schema_sha:,rows:}))
