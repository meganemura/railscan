# frozen_string_literal: true
require "prism"
module PermitResult
  module_function

  def apply(dir,data)
    endings = {"permit"=>"permit_filters(filters, on_unpermitted:", "permit_filters"=>"params.permit!", "permit!"=>"self"}
    chain = data.fetch("permit_chain")
    return unless chain.map(&:first) == endings.keys
    parsed = Prism.parse_file(data.fetch("source"))
    return unless parsed.success?
    chain.each do |name,owner,original,file,line|
      return unless owner == "ActionController::Parameters" && original == name && file == data["source"]
      node = parsed.value.breadth_first_search { Prism::DefNode === _1 && _1.name.to_s == name && _1.location.start_line == line }
      return unless node && Prism::StatementsNode === node.body
      tail = node.body.body.last.slice
      return unless name == "permit" ? tail.start_with?(endings[name]) : tail == endings[name]
      return if name == "permit_filters" && node.body.body.first.slice != "params = self.class.new"
    end
    file = File.join(dir,"action_controller/parameters.rbs")
    signature = File.read(file)
    return unless signature.sub!(/^(  def permit: .* -> )untyped$/) { $1 + "::ActionController::Parameters" }
    File.write(file,signature)
    true
  end
end
