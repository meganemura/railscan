# frozen_string_literal: true
require_relative "request"
def lower(body)
  ast = Prism.parse("def test; #{body}; end")
  raise body unless ast.success?
  RequestShape.lower(ast.value.statements.body.first.body)
end
{
  "params.expect(item: [:name])"=>["expectHash"],
  "params.require(:item).permit(:name)"=>["require","permit"],
  "params.permit(:name).merge(other: @x.id)"=>["merge","permit"],
  "x=params.permit(:name); x[:name]=false; x"=>["local","permit"],
  "@x ||= params.permit(:name)"=>["memo","permit"]
}.each { |body,want| raise body unless lower(body) == want }
[
  "params.expect(:item)", "params.expect(item: [[:name]])",
  "params.expect(item: [:name], user: [:name])", "params.expect(item: [])",
  "params.require(:item)", "other.permit(:name)", "params&.permit(:id)",
  "params.permit(:name).merge(other: (return 1 if flag))",
  "x=params.permit(:name); x=nil; x", "x=params.permit(:name); x[:name]=false; y",
  "x=params.permit(:name); return nil; x", "params.permit(:name) { return nil }"
].each { |body| raise body if lower(body) }
puts "5 accepted, 12 rejected"
