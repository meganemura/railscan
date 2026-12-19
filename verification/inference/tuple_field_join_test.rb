# frozen_string_literal: true
require_relative "tuple_field_join"
def join(src,lib)
  tree = Prism.parse(lib)
  raise unless tree.success?
  owner = tree.value.statements.body.first
  helpers = owner.body.body.grep(Prism::DefNode).filter_map { TupleFieldJoin.helper(_1) }
  sites = {}
  Prism.parse(src).value.breadth_first_search do |n|
    if Prism::CallNode === n && n.receiver&.slice == owner.constant_path.slice
      hits = helpers.select { _1[:name] == n.name }
      sites[[Digest::SHA256.hexdigest(src),n.location.start_offset,n.receiver.name,n.name]] = hits.first if hits.one?
    end
    false
  end
  raise unless TupleFieldJoin.fields(src,sites,closed:false).empty?
  TupleFieldJoin.fields(src,sites,closed:true)
end
src = <<~CODE
  class Panel
    def display
      return if (@icon = Theme.icon)
      [[1,:blue],[2,:red]].each do |id,label|
        break if id == 2
        @icon = label
      end
    end
  end
CODE
lib = "module Theme; def self.icon; if enabled; :logo; end; end; end"
raise unless join(src,lib).dig(:@icon,:type) == "::Symbol | nil"
raise unless join(src,lib.sub(":logo","unknown")).empty?
raise unless join(src,lib.sub("if enabled","return unknown if debug; if enabled")).empty?
raise unless join(src.sub("@icon = label","@icon = label; @icon = other"),lib).empty?
if ARGV.first
  root = ARGV.first
  app = File.read(File.join(root,"app/controllers/application_controller.rb"))
  mod = File.read(File.join(root,"app/helpers/traffic_helper.rb"))
  before = TupleFieldJoin.fields(app,{},closed:true)
  after = join(app,mod)
  p [before.keys,after.transform_values { |e| [e[:type],e[:edges].size] }]
  raise unless after.dig(:@traffic_logo,:type) == "::Symbol | nil" && after.dig(:@traffic_bg_color,:type) == "::String | nil"
end
