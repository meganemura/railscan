# frozen_string_literal: true
require "prism"
require "digest"
require_relative "count_scope_graph"
def plain(source)
  ast = Prism.parse(source)
  raise unless ast.success?
  ScopeBranches.plain?(ast.value.statements.body.first)
end
q = 'if user&.admin?; all; else; q = where(paid: true).where.not(id: 1); user ? q.or(where(user: user)) : q; end'
raise unless plain(q)
["group(:id)","unknown_scope","q.group(:id)","q.merge(User.all)","where()"].each do |expr|
  raise expr if plain(q.sub("where(user: user)",expr))
end
raise if plain(q.sub("user ?","(q = group(:id)) ?"))
raise if plain(q.sub("all;","return all;"))
if ARGV.first
  entry = CountScopeGraph.index(ARGV.first).fetch(["Story","visible_to"]).first
  raise unless ScopeBranches.plain?(entry.first)
  p entry.last
end
