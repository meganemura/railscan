# frozen_string_literal: true
require_relative "request_vote"
def trace(text)
  ast = Prism.parse("def fetch; #{text}; end")
  raise text unless ast.success?
  VoteShape.lower(ast.value.statements.body.first.body)
end
source = <<~RB
  item = Entry.preload(:author).find_by(short_id: params[:id])
  item ||= Entry.preload(:author).find(params[:id]) if @user&.is_admin?
  if @user && item
    item.current_vote = Vote.find_by(entry: item.id)
  end
  item
RB
raise unless trace(source) == "Entry"
[["||=", "="],["&&", "||"],["item.current_vote", "other.current_vote"],
 ["Vote.find_by(entry: item.id)", "(item = nil)"],[".find(", ".find_by("],
 ["Entry", "Post"],["item.current_vote", "item&.current_vote"]].each do |from,to|
  raise from if trace(source.sub(from,to))
end
