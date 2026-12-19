require "active_record"
require "sqlite3"
require "active_support/core_ext/string/output_safety"
require "prism"
require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
proof=JSON.parse(File.read("#{root}/super276-proof.json"))
raise unless pins==proof["pins"]
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
proof["rows"].each do |row|
  name=row["name"]
  table=row["owner"].underscore.pluralize
  db.create_table(table){|t|t.text name,null:!row["column"].include?("null: false");t.text :description;t.text :url}
  model=Object.const_set(row["owner"],Class.new(ActiveRecord::Base))
  src=sources.fetch(row["path"])
  names=[name]
  names<<"parsed_links" unless model.name=="ModNote"
  names<<"description_or_story_text" if model.name=="Story"
  names.each do |method|
    node=Prism.parse(src).value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==method}
    model.class_eval(node.slice,row["path"],node.location.start_line)
  end
  draft=model.new
  owner=draft.method(name).super_method.owner
  raise unless owner==model.send(:generated_attribute_methods)
  raise unless draft.public_send(name).nil?
  draft[name]="abc"
  raise unless draft.public_send(name).is_a?(ActiveSupport::SafeBuffer)
  draft[name]=nil
  if model.name=="Story"
    raise unless draft.parsed_links==[]
    draft[:description]="present"
    begin
      draft.description_or_story_text
      raise "missing nil"
    rescue NoMethodError=>e
      raise unless e.name==:gsub && e.receiver.nil?
    end
  elsif model.name=="Comment"
    begin
      draft.parsed_links
      raise "missing nil"
    rescue NoMethodError=>e
      raise unless e.name==:scan && e.receiver.nil?
    end
  end
  model.include(Module.new{define_method(name){:other}})
  raise if draft.method(name).super_method.owner==owner
  begin
    draft.public_send(name)
    raise "override not detected"
  rescue NoMethodError=>e
    raise unless e.name==:html_safe
  end
  puts "#{name} generated, nullable, safe buffer, replacement checked"
end
