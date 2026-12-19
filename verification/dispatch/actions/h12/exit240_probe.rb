require "action_controller"
require "prism"
require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
proof=JSON.parse(File.read("#{root}/exit239.json"))
raise unless proof["inputs"]==pins
class Tag
  def self.where(**) = Object.new
end
class User240
  def is_moderator? = false
end
class Other240
  def permit(*) = {tags: ["x"]}
end
counts=Hash.new(0)
proof.fetch("rows").each do |row|
  path,line,name=row.values_at("path","line","name")
  node=Prism.parse(sources.fetch(path)).value.breadth_first_search{|n|Prism::DefNode===n && n.location.start_line==line && n.name.to_s==name}
  key=row.fetch("needs").grep(/^:/).fetch(0).delete_prefix(":").to_sym
  host=Class.new do
    attr_accessor :params
    def initialize
      @user=User240.new
    end
  end
  host.class_eval(node.slice,path,line)
  receiver=host.new
  [{title:"t",tags:["t"],username:"u"},false,1,"x",["x"],Other240.new].each do |value|
    receiver.params=ActionController::Parameters.new(key=>value)
    begin
      v=receiver.public_send(name)
      if Hash===value
        raise unless v.is_a?(ActionController::Parameters) && v.permitted?
        counts[:parameters]+=1
      elsif Other240===value
        raise unless v.instance_of?(Hash)
        counts[:foreign]+=1
      else
        raise "unexpected normal return"
      end
    rescue NoMethodError=>e
      raise unless e.name==:permit && e.receiver==value
      counts[:missing]+=1
    rescue TypeError
      raise unless Other240===value && row["via"]
      counts[:foreign_failed_later]+=1
    end
  end
end
p counts
